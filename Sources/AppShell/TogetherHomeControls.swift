import SwiftUI

struct TogetherHomeSharingActions: View {
    let room: TogetherRoom
    let copy: TogetherHomeCopy
    let show: () -> Void
    @EnvironmentObject private var together: TogetherStore
    private var recipientNames: String {
        let targets = Set(together.sharingTargets)
        let names = room.members.filter { targets.contains($0.id) }.map { copy.participant($0) }
        return names.formatted(.list(type: .and).locale(Locale(identifier: copy.language.localeIdentifier)))
    }
    private var mine: TogetherMember? { room.members.first { $0.id == room.me } }

    var body: some View {
        if together.sharing || mine?.until != nil {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                let point = mine?.visiblePoint(.now)
                let status = point == nil ? copy.location.locating : copy.location.live
                Label(together.sharing ? status : copy.location.remote, systemImage: "location.fill")
                    .font(.headline).fixedSize(horizontal: false, vertical: true)
                if !recipientNames.isEmpty {
                    Text(verbatim: recipientNames).font(.body).fixedSize(horizontal: false, vertical: true)
                }
                if let until = mine?.until {
                    Text(copy.location.until(Date(timeIntervalSince1970: until / 1000)))
                        .font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                if let point {
                    Text(copy.location.lastSent + " · " + copy.observer.locatorTime(point.measuredAt))
                        .font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                TogetherHomeStop(copy: copy)
            }.iumrahCard()
        } else {
            Button(action: show) { Label(copy.location.share, systemImage: "location") }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .disabled(together.stopping)
                .accessibilityIdentifier("together.location.configure")
        }
    }
}

struct TogetherHomeStop: View {
    let copy: TogetherHomeCopy
    @EnvironmentObject private var together: TogetherStore
    var body: some View {
        Button(role: .destructive) { together.stop() } label: {
            Label(copy.location.stop, systemImage: "stop.circle")
                .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
        }.accessibilityIdentifier("together.location.stop")
    }
}

struct TogetherHomeSharing: View {
    let roomID: String
    let sender: String
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var selection: Set<String> = []
    @State private var length: FamilyLocationLength = .hour
    @State private var battery = false
    @State private var background = false
    @State private var unableToStart = false
    private var copy: TogetherHomeCopy { .init(language: settings.language) }
    private var room: TogetherRoom? {
        guard let room = together.room, room.id == roomID, room.me == sender else { return nil }
        return room.visible(at: .now)
    }

    var body: some View {
        NavigationStack {
            TogetherHomePage {
                if let room {
                    let members = room.members.filter { $0.id != room.me }
                    people(members)
                    options(room)
                    if unableToStart {
                        Text(copy.location.interrupted).font(IumrahType.secondary).foregroundStyle(.secondary)
                    }
                    Button(copy.location.start) {
                        guard scene == .active, !together.sharing, !together.stopping,
                              let recipients = self.room?.sharingRecipients(selection, by: sender) else { return }
                        together.start(hours: length.rawValue, targets: recipients,
                                       battery: battery, background: background)
                        if together.sharing || together.error != nil { dismiss() } else { unableToStart = true }
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .disabled(together.sharing || together.stopping || room.sharingRecipients(selection, by: sender) == nil)
                    .accessibilityIdentifier("together.location.start")
                } else {
                    Text(copy.observer.locatorAccessEnded).iumrahCard()
                }
            }
            .navigationTitle(copy.location.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copy.sender.cancel) { dismiss() }
                }
            }
        }
        .opacity(scene == .active ? 1 : 0)
        .accessibilityHidden(scene != .active)
        .onChange(of: room?.members.map(\.id)) { _, members in
            guard let members, members.count > 1 else { dismiss(); return }
            if !selection.isSubset(of: Set(members)) { selection.removeAll() }
        }
        .onChange(of: room?.members.first(where: { $0.id == sender })?.until) { _, until in
            if until != nil { dismiss() }
        }
    }

    private func people(_ members: [TogetherMember]) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahFoundationSectionTitle(title: copy.audience)
            ForEach(members) { person in
                Toggle(isOn: Binding(get: { selection.contains(person.id) }, set: { enabled in
                    if enabled { selection.insert(person.id) } else { selection.remove(person.id) }
                })) {
                    Text(verbatim: copy.participant(person)).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                .accessibilityIdentifier("together.location.recipient")
            }
        }.iumrahCard()
    }

    private func options(_ room: TogetherRoom) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Picker(copy.location.period, selection: $length) {
                ForEach(FamilyLocationLength.allCases, id: \.rawValue) { duration in
                    Text(copy.location.duration(duration)).tag(duration)
                }
            }.pickerStyle(.menu)
                .frame(maxWidth: .infinity, minHeight: IumrahFoundation.Size.minimumTapTarget, alignment: .leading)
            TimelineView(.everyMinute) { tick in
                let until = min(Date(timeIntervalSince1970: room.until / 1000),
                                max(tick.date, .now).addingTimeInterval(TimeInterval(length.rawValue * 3_600)))
                Text(copy.location.until(until)).font(IumrahType.secondary).foregroundStyle(.secondary)
            }
            Divider()
            #if !targetEnvironment(macCatalyst)
            Toggle(FamilyRight.battery.title(copy.language), isOn: $battery)
                .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                .accessibilityIdentifier("together.location.battery")
            #endif
            if FamilyLocationPublisher.backgroundSupported {
                Toggle(copy.location.background, isOn: $background)
                    .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                    .accessibilityIdentifier("together.location.background")
            }
            Text(background ? copy.location.backgroundHint : copy.location.foregroundHint)
                .font(IumrahType.secondary).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }.iumrahCard()
    }
}

struct TogetherHomeSignals: View {
    let room: TogetherRoom
    let copy: TogetherHomeCopy
    @EnvironmentObject private var together: TogetherStore
    @Environment(\.scenePhase) private var scene
    @State private var pending = ""
    @State private var confirming = false
    @State private var sending = false
    @State private var meetingAt: Double?
    private var me: TogetherMember? { room.members.first { $0.id == room.me } }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            if let status = copy.signal(me?.signal) {
                Text(verbatim: copy.mine + " · " + status).font(.headline)
                if let stamp = me?.signalAt {
                    Text(copy.observer.locatorTime(stamp)).font(IumrahType.secondary).foregroundStyle(.secondary)
                }
            }
            Menu {
                option("ok", symbol: "checkmark.circle")
                option("arrived", symbol: "mappin.and.ellipse")
                if room.meeting != nil { option("going", symbol: "figure.walk") }
                option("help", symbol: "hand.raised")
                if me?.signal != nil {
                    Divider()
                    Button(copy.observer.clearSignal) { send("clear") }
                }
            } label: {
                HStack {
                    if sending { ProgressView().accessibilityHidden(true) }
                    Label(copy.observer.sendMessage, systemImage: "bubble.left")
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, minHeight: 44)
            }.disabled(sending).accessibilityIdentifier("together.status")
        }
        .iumrahCard()
        .alert(copy.signal(pending) ?? copy.observer.sendMessage, isPresented: $confirming) {
            Button(copy.observer.sendMessage) { send(pending) }
            Button(copy.sender.cancel, role: .cancel) {}
        } message: {
            Text(copy.signalAudience)
        }
        .onChange(of: room.meeting?.at) { _, _ in
            if pending == "going" || pending == "arrived" { confirming = false }
        }
    }

    private func send(_ kind: String) {
        guard !sending, scene == .active, let current = together.room?.visible(at: .now),
              current.id == room.id, current.me == room.me, current.members.count > 1,
              kind == "clear" || copy.signal(kind) != nil else { return }
        if kind == "going" || kind == "arrived" {
            guard current.meeting?.at == meetingAt, kind != "going" || meetingAt != nil else { return }
        }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            let ok = await together.send(.init(op: "signal", roomID: room.id, kind: kind))
            guard scene == .active, room.id == together.room?.id else { return }
            if ok { IumrahHaptics.success() } else { IumrahHaptics.error() }
        }
    }

    @ViewBuilder private func option(_ kind: String, symbol: String) -> some View {
        if let text = copy.signal(kind) {
            Button {
                pending = kind
                meetingAt = room.meeting?.at
                confirming = true
            } label: { Label(text, systemImage: symbol) }
        }
    }
}

/// Consistent breathing room and readable line lengths on iPhone, iPad and Catalyst.
struct TogetherHomePage<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) { content() }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .privacySensitive()
    }
}
