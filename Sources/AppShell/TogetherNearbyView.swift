import SwiftUI

/// Presented after a deliberate Find Nearby action on a specific companion.
/// A trip invitation alone never activates either radio.
@MainActor
struct TogetherNearbyView: View {
    let roomID: String
    let memberID: String
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var requestBusy = false
    @State private var sent = false
    @State private var requestTask: Task<Void, Never>?
    @State private var retry = UUID()
    @State private var needsRestart = false
    @State private var enteredForeground = false

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction) && canImport(CoreBluetooth)
    @StateObject private var radio = TogetherNearbyRadio()
    #endif

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var room: TogetherRoom? {
        guard case let .nearby(id, target) = together.sheet, id == roomID, target == memberID,
              let room = together.room, room.id == roomID, room.me != memberID else { return nil }
        return room.visible(at: .now)
    }
    private var person: TogetherMember? { room?.members.first { $0.id == memberID } }
    private var answering: Bool {
        TogetherIncomingRequest(.nearby, in: room)?.sender == memberID
    }
    private var active: Bool { enteredForeground && person != nil && !needsRestart }

    var body: some View {
        ScrollView {
            VStack(spacing: IumrahFoundation.Space.md) {
                if let person {
                    TogetherRequestsView(soundOnly: true)
                    Text(TogetherHomeCopy(language: settings.language).participant(person))
                        .font(IumrahType.display)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    search
                    if person.sound {
                        Button(action: askSound) {
                            if requestBusy { ProgressView() }
                            else { Label(sent ? copy.locatorSent : copy.radioAskSound, systemImage: sent ? "checkmark" : "speaker.wave.2") }
                        }
                        .buttonStyle(IumrahSecondaryButtonStyle())
                        .disabled(requestBusy || sent || phase != .active)
                        .accessibilityLabel(sent ? copy.locatorSent : copy.radioAskSound)
                        .accessibilityIdentifier("together.askSound")
                    }
                    if let error = together.error {
                        Text(error).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    }
                } else {
                    ContentUnavailableView(copy.locatorAccessEnded, systemImage: "person.crop.circle.badge.xmark")
                }
            }
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .padding(IumrahDesign.pagePadding)
        }
        .background(Color.iumrahPageBackground)
        .navigationTitle(copy.radioFind)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: close) { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
            }
        }
        .privacySensitive()
        .opacity(phase == .active ? 1 : 0)
        .accessibilityHidden(phase != .active)
        .onChange(of: phase, initial: true) { _, scene in
            if scene == .active { enteredForeground = true }
            if scene == .background { interrupt() }
        }
        .task(id: phase) {
            // A system permission prompt briefly makes the scene inactive.
            // Rotating the tokens there would disconnect the accepting phone.
            // Backgrounding always stops immediately, even during this grace.
            guard phase == .inactive else { return }
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            guard !Task.isCancelled, phase == .inactive else { return }
            interrupt()
        }
        .onChange(of: person?.sound) { _, allowed in if allowed != true { cancelSoundRequest() } }
        .onChange(of: person?.id) { _, id in if id != memberID { interrupt() } }
        .onChange(of: room?.me) { old, new in if old != nil && old != new { interrupt() } }
        .onDisappear { stop() }
        .task(id: active ? retry : nil) {
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction) && canImport(CoreBluetooth)
            guard active, !Task.isCancelled else { return }
            guard phase == .active else { interrupt(); return }
            await radio.start(store: together, roomID: roomID, memberID: memberID, answering: answering)
            #endif
        }
    }

    @ViewBuilder private var search: some View {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction) && canImport(CoreBluetooth)
        if let reason = radio.reason {
            VStack(spacing: IumrahFoundation.Space.md) {
                Image(systemName: "location.slash").font(.largeTitle).accessibilityHidden(true)
                Text(reason == .timedOut ? copy.radioTimeout : copy.radioEnded).font(IumrahType.sectionTitle)
                Text(reason == .denied ? copy.radioCheck : copy.radioAlternative)
                    .foregroundStyle(Color.iumrahMuted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .iumrahCard()
            Button(copy.radioRetry) {
                guard phase == .active, person != nil else { return }
                IumrahHaptics.selection()
                enteredForeground = true
                retry = UUID()
                needsRestart = false
            }.buttonStyle(IumrahPrimaryButtonStyle())
        } else {
            TogetherNearbyInstrument(reading: radio.reading, copy: copy)
            Button(copy.radioStop, action: close)
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("together.endPeer")
        }
        #else
        ContentUnavailableView(copy.radioUnavailable, systemImage: "location.slash",
                               description: Text(copy.radioAlternative))
        #endif
    }

    private func close() {
        stop()
        dismiss()
    }
    private func interrupt() {
        enteredForeground = false
        needsRestart = true
        stop()
    }
    private func stop() {
        cancelSoundRequest()
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction) && canImport(CoreBluetooth)
        radio.stop()
        #endif
    }
    private func cancelSoundRequest() {
        requestTask?.cancel()
        requestTask = nil
        requestBusy = false
        sent = false
    }

    private func askSound() {
        guard person?.sound == true, !requestBusy, !sent, phase == .active else { return }
        requestBusy = true
        requestTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    requestBusy = false
                    requestTask = nil
                }
            }
            guard !Task.isCancelled, person?.sound == true, phase == .active else { return }
            let ok = await together.send(.init(op: "askSound", roomID: roomID, target: memberID))
            guard !Task.isCancelled, person?.sound == true else { return }
            requestBusy = false
            guard ok else { return }
            sent = true
            if phase == .active { IumrahHaptics.soft() }
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            sent = false
        }
    }
}

private struct TogetherNearbyInstrument: View {
    let reading: TogetherRadioReading
    let copy: FamilyObserverCopy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotation = 0.0

    private var bearing: Double? {
        if case let .precise(_, angle) = reading { return angle }
        return nil
    }

    private var title: String {
        switch reading {
        case .waiting: return copy.radioWaiting
        case .searching: return copy.radioLooking
        case .unavailable: return copy.radioUnavailable
        case .bluetooth(let strength): return copy.radioStrength(strength)
        case .precise(let meters, _): return copy.radioDistance(meters)
        }
    }
    private var subtitle: String {
        switch reading {
        case .waiting, .searching: return copy.radioKeepOpen
        case .unavailable: return copy.radioSettings
        case .bluetooth: return copy.radioBluetooth
        case .precise: return copy.radioHeading(reading.bearing)
        }
    }

    var body: some View {
        VStack(spacing: IumrahFoundation.Space.md) {
            ZStack {
                Circle().fill(Color.iumrahRaisedBackground)
                switch reading {
                case .bluetooth(let strength):
                    // Relative strength only. Never estimate meters from RSSI.
                    HStack(alignment: .bottom, spacing: 9) {
                        ForEach(1...3, id: \.self) { bar in
                            Capsule()
                                .fill(Color.iumrahInk.opacity(bar <= strength ? 1 : 0.15))
                                .frame(width: 14, height: CGFloat(bar * 22 + 8))
                        }
                    }
                    .animation(reduceMotion ? nil : IumrahFoundation.Motion.change, value: strength)
                case .precise where bearing != nil:
                    Image(systemName: "location.north.fill")
                        .font(.system(size: 76, weight: .semibold))
                        .rotationEffect(.radians(rotation))
                case .precise: Image(systemName: "ruler").font(.largeTitle)
                case .unavailable: Image(systemName: "antenna.radiowaves.left.and.right.slash").font(.largeTitle)
                case .waiting, .searching:
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 54, weight: .medium))
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: 180, maxHeight: 180)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
            .onChange(of: bearing, initial: true) { old, angle in
                guard let angle else { return }
                withAnimation(reduceMotion || old == nil ? nil : .easeOut(duration: 0.13)) {
                    rotation = TogetherRadioReading.nearestRotation(from: rotation, to: angle)
                }
            }
            Text(title).font(IumrahType.display).monospacedDigit()
            Text(subtitle).font(IumrahType.body).foregroundStyle(Color.iumrahMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, IumrahFoundation.Space.sm)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle)
        .accessibilityIdentifier("together.reading")
        .iumrahCard()
    }
}
