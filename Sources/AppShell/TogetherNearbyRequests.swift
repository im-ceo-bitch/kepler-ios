import SwiftUI
import AVFoundation
import UIKit

/// No audio or radio is started by an incoming request, a timer, or a refresh.
@MainActor
struct TogetherRequestsView: View {
    var soundOnly = false
    var soundSuspended = false
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.iumrahTabIsActive) private var tabActive
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @State private var job: Task<Void, Never>?
    @State private var player: AVAudioPlayer?
    @State private var playingFor: TogetherIncomingRequest?
    @State private var soundFailure = false
    @State private var ticket = UUID()

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var room: TogetherRoom? {
        guard !suppressed, tabActive, phase == .active,
              let room = together.room?.visible(at: .now) else { return nil }
        // The view behind a sheet must not acknowledge or play a second request.
        if soundOnly {
            guard case let .nearby(id, _) = together.sheet, id == room.id else { return nil }
        } else if together.sheet != nil { return nil }
        return room
    }

    var body: some View {
        if let room {
            let sound = soundSuspended ? nil : TogetherIncomingRequest(.sound, in: room)
            let nearby = soundOnly ? nil : TogetherIncomingRequest(.nearby, in: room)
            if job != nil || soundFailure || sound != nil || nearby != nil {
                VStack(spacing: IumrahFoundation.Space.sm) {
                    if playingFor != nil {
                        Button(action: reset) {
                            Label(player == nil ? FamilySenderCopy(language: settings.language).cancel : copy.radioStopSound,
                                  systemImage: player == nil ? "xmark" : "speaker.slash.fill")
                        }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                        .accessibilityIdentifier("together.stopSound")
                    } else if let sound { request(sound, in: room) }
                    if soundFailure {
                        Text(copy.radioSoundError).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    }
                    if let nearby { request(nearby, in: room) }
                }
                .privacySensitive()
                .onDisappear { reset() }
                .onChange(of: room.me) { _, _ in reset() }
                .onChange(of: room.id) { _, _ in reset() }
                .onChange(of: soundSuspended) { _, suspended in if suspended { reset() } }
                .onChange(of: player == nil || playingFor?.allowsPlayback(in: room) == true) { _, allowed in
                    if !allowed { reset() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    reset()
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
                    if playingFor != nil { reset() }
                }
            }
        }
    }

    @ViewBuilder private func request(_ item: TogetherIncomingRequest, in room: TogetherRoom) -> some View {
        if let sender = room.members.first(where: { $0.id == item.sender }) {
            let name = TogetherHomeCopy(language: settings.language).participant(sender)
            let sound = item.kind == .sound
            let action = sound ? copy.radioPlay : copy.radioFind
            let question = sound ? copy.radioSoundRequest : copy.radioRequest
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                Label(name, systemImage: sound ? "speaker.wave.2" : "location.north.circle")
                    .font(IumrahType.cardTitle).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(question).font(IumrahType.body).fixedSize(horizontal: false, vertical: true)
                Button(action) { respond(item, accept: true) }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityLabel(action + " · " + name)
                    .accessibilityIdentifier(sound ? "together.play" : "together.respond")
                Button(copy.decline) { respond(item, accept: false) }
                    .buttonStyle(IumrahSecondaryButtonStyle())
                    .accessibilityLabel(copy.decline + " · " + name + " · " + question)
                    .accessibilityIdentifier(sound ? "together.declineSound" : "together.declineNearby")
            }
            .disabled(job != nil)
            .iumrahCard()
        }
    }

    private func respond(_ item: TogetherIncomingRequest, accept: Bool) {
        guard job == nil, item == TogetherIncomingRequest(item.kind, in: room),
              item.kind != .sound || !soundSuspended else { return }
        if accept && item.kind == .nearby {
            reset()
            together.nearby(item.sender)
            return
        }
        let key = UUID()
        ticket = key
        soundFailure = false
        playingFor = accept ? item : nil
        job = Task { @MainActor in
            defer {
                if ticket == key {
                    player?.stop()
                    player = nil
                    playingFor = nil
                    job = nil
                }
            }
            guard ticket == key, !Task.isCancelled, item == TogetherIncomingRequest(item.kind, in: room) else { return }
            let ok = await together.send(.init(op: item.kind == .sound ? "clearSound" : "clearNearby",
                                               roomID: item.roomID, target: item.sender, at: item.at))
            guard ok, accept, ticket == key, !Task.isCancelled, !soundSuspended,
                  item.allowsPlayback(in: room), UIApplication.shared.applicationState == .active else { return }
            guard let url = Bundle.main.url(forResource: "iumrah-notification", withExtension: "wav"),
                  let sound = try? AVAudioPlayer(contentsOf: url) else { soundFailure = true; return }
            let remaining = item.at / 1_000 + 120 - Date.now.timeIntervalSince1970
            guard remaining > 0, UIApplication.shared.applicationState == .active else { return }
            sound.numberOfLoops = 2
            guard sound.play() else { soundFailure = true; return }
            player = sound
            try? await Task.sleep(for: .seconds(min(8, remaining, sound.duration * 3 + 0.1)))
        }
    }

    private func reset() {
        ticket = UUID()
        job?.cancel()
        job = nil
        player?.stop()
        player = nil
        playingFor = nil
        soundFailure = false
    }
}
