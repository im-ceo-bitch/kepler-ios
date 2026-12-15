#if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
import Foundation
import CoreLocation
import Combine

/// Opt-in build only. Never auto-enroll or request Always on app launch.
@MainActor final class IumrahFamilyLocationPushEnrollment: ObservableObject {
    static let shared = IumrahFamilyLocationPushEnrollment()
    @Published private(set) var message: String?
    @Published private(set) var activeLink: String?
    private let manager = CLLocationManager()
    private var generation = UUID()
    private var accountToken: String?
    private var authorizationSession: AnyObject?
    private var pending = false
    private var expiry: Task<Void, Never>?
    private init() {}
    func start(link: IumrahFamilyLink, token: String) {
        guard IumrahClientReleasePolicy.familyEnabled, link.mySharing() else { message = "Сначала разрешите обмен позицией."; return }
        guard manager.authorizationStatus == .authorizedAlways else {
            if manager.authorizationStatus == .notDetermined || manager.authorizationStatus == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
            message = "Для удалённого запроса разрешите геопозицию «Всегда», затем повторите действие."; return
        }
        guard activeLink == nil, !pending else { message = "Сначала остановите предыдущий сеанс."; return }
        generation = UUID(); let current = generation; accountToken = token; pending = true
        if #available(iOS 18.0, *) { authorizationSession = CLServiceSession(authorization: .always) }
        let linkID = link.id
        let end = min(Date(timeIntervalSince1970: link.myShareUntil / 1000), .now.addingTimeInterval(3600))
        manager.startMonitoringLocationPushes { [weak self] data, error in
            let device = data?.map { String(format: "%02x", $0) }.joined()
            let success = error == nil
            Task { @MainActor in
                guard let self, self.generation == current, self.accountToken == token else { return }
                guard success, let device else { self.stop(); self.message = "Location Push недоступен: проверьте разрешения Apple."; return }
                do {
                    _ = try await IumrahFamilyService.send(.init(action: "locationDevice", id: linkID, deviceToken: device, locationPushConsent: true), token: token)
                    guard self.generation == current, self.accountToken == token else { _ = try? await IumrahFamilyService.send(.init(action: "stopLocationDevice", id: linkID), token: token); return }
                    self.pending = false; self.activeLink = linkID; self.message = "Удалённые запросы разрешены до " + end.formatted(date: .omitted, time: .shortened)
                    self.expiry = Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
                        if !Task.isCancelled, self?.generation == current { self?.stop() }
                    }
                } catch { self.stop(); self.message = "Сервер не подтвердил регистрацию Location Push." }
            }
        }
    }
    func stop() {
        let oldLink = activeLink, oldToken = accountToken
        generation = UUID(); pending = false; expiry?.cancel(); expiry = nil; activeLink = nil; accountToken = nil
        if #available(iOS 18.0, *), let session = authorizationSession as? CLServiceSession { session.invalidate() }
        authorizationSession = nil
        manager.stopMonitoringLocationPushes()
        if let oldLink, let oldToken { Task { _ = try? await IumrahFamilyService.send(.init(action: "stopLocationDevice", id: oldLink), token: oldToken) } }
    }
    func validateScope(_ token: String?) { if accountToken != nil && accountToken != token { stop() } }
}
#endif
