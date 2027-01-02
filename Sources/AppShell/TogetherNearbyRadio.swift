#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction) && canImport(CoreBluetooth)
import Foundation
import Combine
import UIKit

/// A sheet owns one search. Tokens change on every retry. Radio measurements
/// are sampled locally; the server sees only a bidirectional, expiring offer.
@MainActor
final class TogetherNearbyRadio: ObservableObject {
    enum End { case stopped, timedOut, denied, ended }
    @Published private(set) var reading = TogetherRadioReading.waiting
    @Published private(set) var reason: End?
    private let bluetooth = IumrahFamilyBluetoothSession()
    private let precise = IumrahFamilyNearbySession()
    private var runID: UUID?
    private var ticker: Task<Void, Never>?
    private var endOffer: (() -> Void)?
    private var lastExchange: ContinuousClock.Instant?
    private var counterpart: TogetherRadioOffer?
    private var lastFeedback: ContinuousClock.Instant?
    private var lastRequest: ContinuousClock.Instant?

    /// A cancelled task can still be inside a network await. Disable hardware
    /// immediately and withdraw the exact previous offer independently of it.
    func stop(_ reason: End = .stopped) {
        runID = nil
        ticker?.cancel()
        ticker = nil
        bluetooth.stop()
        precise.stop()
        counterpart = nil
        lastExchange = nil
        lastFeedback = nil
        reading = .waiting
        self.reason = reason
        let end = endOffer
        endOffer = nil
        end?()
    }

    func start(store: TogetherStore, roomID: String, memberID: String, answering: Bool) async {
        if runID != nil { stop() }
        guard !Task.isCancelled, UIApplication.shared.applicationState == .active,
              let room = store.room?.visible(at: .now), room.id == roomID, room.me != memberID,
              room.members.contains(where: { $0.id == memberID }) else { stop(.ended); return }
        let senderID = room.me
        let id = UUID()
        runID = id
        reason = nil
        let beginning = ContinuousClock.now
        // Both use the same foreground exchange, even when precision becomes
        // unavailable on only one of the phones or the user denies UWB.
        let offer = TogetherRadioOffer(ble: bluetooth.start(afterPeer: true), uwb: precise.start())
        guard let raw = try? offer.wire() else { stop(.denied); return }
        let withdraw = { [weak store] () -> Void in
            Task { @MainActor in
                await store?.endPeer(roomID: roomID, target: memberID, peer: raw)
            }
        }
        endOffer = withdraw
        ticker = Task { [weak self] in
            while !Task.isCancelled, self?.runID == id {
                self?.sample(beginning: beginning)
                // The waiting screen has no measurements to animate. Keep
                // the timeout watchdog without waking ten times per second.
                let interval = self?.counterpart == nil ? 500 : 100
                try? await Task.sleep(for: .milliseconds(interval))
            }
        }
        defer { if runID == id { stop() } }
        var needsInvite = !answering
        while !Task.isCancelled, runID == id {
            // If the user retries during the 20s cooldown, they can still
            // connect immediately. Send at most one invitation per attempt.
            if needsInvite, counterpart == nil,
               lastRequest.map({ ContinuousClock.now - $0 >= .seconds(20) }) != false {
                let sent = await store.send(.init(op: "askNearby", roomID: roomID, target: memberID, peer: raw))
                guard !Task.isCancelled, runID == id else { return }
                lastRequest = .now
                // A sheet reopened during server-side cooldown can retry once.
                needsInvite = !sent && lastExchange == nil
            }
            do {
                let peer = try await store.exchange(roomID: roomID, target: memberID, peer: raw)
                guard !Task.isCancelled, runID == id else { return }
                guard UIApplication.shared.applicationState != .background,
                      let current = store.room?.visible(at: .now), current.id == roomID, current.me == senderID,
                      current.members.contains(where: { $0.id == memberID }) else { stop(.ended); return }
                lastExchange = .now
                if let peer {
                    guard let decoded = TogetherRadioOffer.parse(peer), decoded.ble != offer.ble else {
                        stop(.denied)
                        return
                    }
                    if let counterpart, counterpart != decoded {
                        // Never silently follow a second device after the other
                        // party has stopped or the offer has been replaced.
                        stop(.ended)
                        return
                    }
                    counterpart = decoded
                    bluetooth.connect(decoded.ble)
                    if let uwb = decoded.uwb { precise.connect(uwb) }
                } else if counterpart != nil {
                    stop(.ended)
                    return
                }
                try await Task.sleep(for: .seconds(4))
            } catch {
                if runID == id { stop(.denied) }
                return
            }
        }
    }

    private func sample(beginning: ContinuousClock.Instant) {
        let clock = ContinuousClock.now
        guard clock - beginning < .seconds(counterpart == nil ? 120 : 300) else {
            stop(.timedOut)
            return
        }
        guard clock - (lastExchange ?? beginning) < .seconds(13) else {
            stop(.denied)
            return
        }
        guard counterpart != nil else { return }
        let sample = TogetherRadioReading.current(
            now: .now, measured: precise.observedAt, distance: precise.distance,
            direction: precise.direction, heard: bluetooth.observedAt,
            rssi: bluetooth.rssi, bluetoothOff: bluetooth.unavailable
        )
        guard sample != reading else { return }
        let acquired = !reading.found && sample.found
        if acquired && lastFeedback.map({ clock - $0 >= .seconds(8) }) != false {
            IumrahHaptics.soft()
            lastFeedback = clock
        }
        reading = sample
    }
}
#endif
