#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
import ActivityKit
import Foundation
import SwiftUI

@MainActor final class IumrahFlightActivityManager: ObservableObject {
    static let shared = IumrahFlightActivityManager()
    @Published private(set) var activeKey: String?
    @Published private(set) var message: String?
    private var listeners: [String: Task<Void, Never>] = [:]
    private var stateListeners: [String: Task<Void, Never>] = [:]
    private var registeredTokens: [String: Data] = [:]
    private var registering: Set<String> = []
    private var generation = UUID()
    private struct Registration: Encodable { let control: String; let bookingID: String; let flightKey: String; let pushToken: String }
    private struct Revocation: Encodable { let control: String }
    private struct Reply: Decodable { let ok: Bool }
    private let path = "/api/package/flights/live-activity"
    private init() { activeKey = Activity<IumrahFlightActivityAttributes>.activities.first?.attributes.flightKey }
    static func key(_ flight: IumrahJourneyFlight) -> String? {
        guard flight.leg.stops == 0, let n = flight.leg.verifiedNumber, let p = IumrahPremiumFlightLeg.localParts(flight.leg.departure, code: flight.leg.origin) else { return nil }
        return [n.replacingOccurrences(of: " ", with: "").uppercased(), p.day, flight.leg.origin.uppercased(), flight.leg.destination.uppercased(), p.time].joined(separator: "|")
    }
    private func state(_ result: IumrahFlightDetailResult?, flight: IumrahJourneyFlight) -> IumrahFlightActivityAttributes.ContentState? {
        guard let result, IumrahFlightIntelligencePolicy.isFresh(result), let d = result.detail, let observed = IumrahFlightIntelligencePolicy.date(result.observedAt), Date().timeIntervalSince(observed) <= 900 else { return nil }
        return .init(status: IumrahFlightIntelligencePolicy.status(d.status), observed: observed.timeIntervalSince1970, departure: IumrahFlightIntelligencePolicy.date(d.departureActualUTC ?? d.departureActual ?? d.departureEstimatedUTC ?? d.departureScheduledUTC)?.timeIntervalSince1970, arrival: IumrahFlightIntelligencePolicy.date(d.arrivalActualUTC ?? d.arrivalActual ?? d.arrivalEstimatedUTC ?? d.arrivalScheduledUTC)?.timeIntervalSince1970, gate: d.departureGate, terminal: d.departureTerminal, baggage: d.baggageBelt)
    }
    func start(_ flight: IumrahJourneyFlight, session: StoredBookingSession, result: IumrahFlightDetailResult?, stillAllowed: () -> Bool) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let key = Self.key(flight), let state = state(result, flight: flight), IumrahFlightTrackingPolicy.canStart(departure: flight.departureDate, arrival: flight.arrivalDate, status: result?.detail?.status, now: .now) else { message = "Живая активность недоступна: проверьте актуальность рейса и настройки iOS."; return }
        guard stillAllowed() else { return }
        let operation = UUID(); generation = operation
        await clearActivities()
        guard generation == operation, stillAllowed() else { return }
        do {
            let attributes = IumrahFlightActivityAttributes(number: flight.leg.number, origin: flight.leg.origin, destination: flight.leg.destination, flightKey: key, bookingID: session.id, control: UUID().uuidString + UUID().uuidString)
            let activity = try Activity.request(attributes: attributes, content: .init(state: state, staleDate: Date(timeIntervalSince1970: state.observed + 900)), pushType: IumrahClientReleasePolicy.remoteFlightActivitiesEnabled ? .token : nil)
            activeKey = key
            message = IumrahClientReleasePolicy.remoteFlightActivitiesEnabled ? "Активность запущена. Подключаем серверные обновления." : "Активность запущена. Обновления только при получении данных в приложении."
            listen(activity, session: session)
        } catch { message = "Не удалось запустить живую активность." }
    }
    private func register(_ token: Data, activity: Activity<IumrahFlightActivityAttributes>, session: StoredBookingSession, epoch: UUID) async {
        guard IumrahClientReleasePolicy.remoteFlightActivitiesEnabled, !Task.isCancelled, epoch == generation, activity.activityState == .active || activity.activityState == .stale,
              registeredTokens[activity.id] != token, !registering.contains(activity.id) else { return }
        guard !session.accessToken.isEmpty else { message = "Для серверного обновления требуется подтверждённый доступ к бронированию."; return }
        registering.insert(activity.id); defer { registering.remove(activity.id) }
        let body = Registration(control: activity.attributes.control, bookingID: session.id, flightKey: activity.attributes.flightKey, pushToken: token.map { String(format: "%02x", $0) }.joined())
        do {
            let reply: Reply = try await APIClient.shared.post(path, body: body, headers: ["x-booking-token": session.accessToken], timeoutInterval: 15)
            guard !Task.isCancelled, epoch == generation, activity.activityState == .active || activity.activityState == .stale else { await revoke(activity.attributes.control); return }
            if reply.ok { registeredTokens[activity.id] = token }
            message = reply.ok ? "Серверные обновления подключены." : "Серверные обновления недоступны."
        } catch {
            if epoch == generation { message = "Серверные обновления недоступны. Данные обновляются в приложении." }
        }
    }
    private func listen(_ activity: Activity<IumrahFlightActivityAttributes>, session: StoredBookingSession) {
        let epoch = generation
        // A restored Activity may already have a token; retry failed registration on foreground reconciliation.
        if let token = activity.pushToken { Task { await register(token, activity: activity, session: session, epoch: epoch) } }
        if listeners[activity.id] == nil {
            listeners[activity.id] = Task { [weak self] in
                guard let self else { return }
                defer { self.listeners[activity.id] = nil }
                for await token in activity.pushTokenUpdates {
                    guard !Task.isCancelled, epoch == self.generation else { return }
                    await self.register(token, activity: activity, session: session, epoch: epoch)
                }
            }
        }
        if stateListeners[activity.id] == nil {
            stateListeners[activity.id] = Task { [weak self] in
                guard let self else { return }
                defer { self.stateListeners[activity.id] = nil }
                for await state in activity.activityStateUpdates {
                    guard !Task.isCancelled, epoch == self.generation else { return }
                    if state == .ended || state == .dismissed {
                        self.listeners.removeValue(forKey: activity.id)?.cancel()
                        self.registeredTokens.removeValue(forKey: activity.id)
                        if self.activeKey == activity.attributes.flightKey { self.activeKey = nil }
                        await self.revoke(activity.attributes.control)
                        return
                    }
                }
            }
        }
    }
    func update(_ flight: IumrahJourneyFlight, bookingID: String, result: IumrahFlightDetailResult?) async {
        guard let key = Self.key(flight), let state = state(result, flight: flight) else { return }
        for activity in Activity<IumrahFlightActivityAttributes>.activities where activity.attributes.flightKey == key && activity.attributes.bookingID == bookingID {
            let content = ActivityContent(state: state, staleDate: Date(timeIntervalSince1970: state.observed + 900))
            if IumrahFlightIntelligencePolicy.terminal(result?.detail?.status) {
                await activity.end(content, dismissalPolicy: .default); await revoke(activity.attributes.control); listeners.removeValue(forKey: activity.id)?.cancel(); stateListeners.removeValue(forKey: activity.id)?.cancel(); registeredTokens.removeValue(forKey: activity.id); activeKey = nil
            } else if state.observed >= activity.content.state.observed { await activity.update(content) }
        }
    }
    func reconcile(_ sessions: [StoredBookingSession]) async {
        for activity in Activity<IumrahFlightActivityAttributes>.activities {
            guard let session = sessions.first(where: { $0.id == activity.attributes.bookingID && [.ready, .travel].contains($0.journeyCandidate.status.phase ?? .discovery) && IumrahJourneyFlight.all($0).contains(where: { Self.key($0) == activity.attributes.flightKey }) }) else {
                listeners.removeValue(forKey: activity.id)?.cancel(); stateListeners.removeValue(forKey: activity.id)?.cancel(); registeredTokens.removeValue(forKey: activity.id); await activity.end(nil, dismissalPolicy: .immediate)
                let control = activity.attributes.control
                Task { await revoke(control) }; continue
            }
            listen(activity, session: session)
        }
        activeKey = Activity<IumrahFlightActivityAttributes>.activities.first?.attributes.flightKey
    }
    func stopAll() async {
        generation = UUID(); await clearActivities()
    }
    private func clearActivities() async {
        listeners.values.forEach { $0.cancel() }; listeners.removeAll()
        stateListeners.values.forEach { $0.cancel() }; stateListeners.removeAll(); registeredTokens.removeAll(); activeKey = nil
        for activity in Activity<IumrahFlightActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
            let control = activity.attributes.control
            Task { await revoke(control) }
        }
    }
    private func revoke(_ control: String) async {
        guard IumrahClientReleasePolicy.remoteFlightActivitiesEnabled else { return }
        let _: Reply? = try? await APIClient.shared.post(path + "/stop", body: Revocation(control: control), timeoutInterval: 10)
    }
}
#endif
