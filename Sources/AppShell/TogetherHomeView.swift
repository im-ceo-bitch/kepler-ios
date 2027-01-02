import SwiftUI

/// The pilgrim's second tab owns one navigation stack. The "Observers" pill
/// reuses the existing sender UI and its independent, per-invitation grants.
struct TogetherHomeView: View {
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var access: FamilyAccessStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var observers = false
    @State private var signIn = false

    private var copy: TogetherHomeCopy { .init(language: settings.language) }
    private var ownRoomMissing: Bool {
        guard let booking = together.bookingID else { return false }
        return !together.rooms.contains { $0.bookingID == booking && $0.owner == $0.me }
    }

    var body: some View {
        IumrahNativeTabPage(.together, onRefresh: {
            if observers { await access.refresh() } else { await together.refresh() }
        }, helpContext: "bookings.lovedOnes", header: {
            IumrahHeaderPills(labels: [copy.party, copy.observers],
                              symbols: ["person.2", "eye"], selection: observers ? 1 : 0) { index in
                withAnimation(reduced ? nil : IumrahFoundation.Motion.press) { observers = index == 1 }
            }
        }) {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
                if bookings.journeySnapshot.presentation.isPreview {
                    Text(copy.sender.preview).iumrahCard()
                } else if observers {
                    if together.sharing { TogetherHomeStop(copy: copy) }
                    FamilySenderView()
                } else if scene != .background, together.matches(account) {
                    TogetherHomeError()
                    if together.rooms.count + (ownRoomMissing ? 1 : 0) > 1 { roomPicker }
                    if let room = together.room?.visible(at: .now) {
                        TogetherHomeRoom(room: room, copy: copy, active: active)
                            .id(room.id)
                    } else {
                        if together.sharing { TogetherHomeStop(copy: copy) }
                        welcome
                    }
                }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.bottom, IumrahDesign.pagePadding)
            .privacySensitive()
        }
        .opacity(scene == .active ? 1 : 0)
        .accessibilityHidden(scene != .active || !active)
        .sheet(isPresented: $signIn) { FamilyEntrySignInView() }
        .onChange(of: together.joined) { _, _ in observers = false }
        .onChange(of: together.room?.id) { _, id in
            if id != nil { observers = false }
        }
        .onChange(of: account.bearerToken) { _, _ in signIn = false }
        .accessibilityIdentifier("together.home")
    }

    private var roomPicker: some View {
        Menu {
            if ownRoomMissing {
                Button(copy.myTrip) { together.select("") }
            }
            ForEach(together.rooms, id: \.id) { room in
                Button {
                    guard room.id != together.room?.id, room.visible(at: .now) != nil else { return }
                    together.select(room.id)
                } label: {
                    if room.id == together.room?.id {
                        Label(copy.title(for: room), systemImage: "checkmark")
                    } else {
                        Text(verbatim: copy.title(for: room))
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: together.room.map { copy.title(for: $0) } ?? copy.myTrip)
                    .font(IumrahType.cardTitle).multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down").font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("together.rooms")
    }

    @ViewBuilder private var welcome: some View {
        if together.rooms.isEmpty && (together.loading || together.hasMembership) {
            if together.error == nil {
                ProgressView().frame(maxWidth: .infinity).accessibilityLabel(copy.location.connecting)
            } else if together.hasMembership {
                // Offline users can still revoke notifications on this device.
                TogetherNotificationSettings()
            }
        } else if together.bookingID != nil && account.isAuthenticated {
            TogetherHomeInvite(copy: copy)
        } else {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                IumrahFoundationSectionTitle(title: copy.observer.connect,
                    subtitle: !account.isAuthenticated ? copy.sender.signIn : copy.sender.noTrips)
                Button { together.scan() } label: {
                    Label(copy.observer.scan, systemImage: "qrcode.viewfinder")
                }.buttonStyle(IumrahPrimaryButtonStyle()).accessibilityIdentifier("together.scan")
                if !account.isAuthenticated {
                    Button(FamilyModeCopy.signIn(settings.language)) { signIn = true }
                        .buttonStyle(IumrahSecondaryButtonStyle())
                }
            }.iumrahCard()
        }
    }
}

private struct TogetherHomeInvite: View {
    let copy: TogetherHomeCopy
    @EnvironmentObject private var together: TogetherStore

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            Image(systemName: "person.2").font(.largeTitle.weight(.medium))
                .frame(width: 68, height: 68)
                .background(Color.iumrahRaisedBackground, in: Circle())
                .accessibilityHidden(true)
            IumrahFoundationSectionTitle(title: copy.observer.connect, subtitle: copy.inviteHint)
            Button { together.add() } label: { Label(copy.add, systemImage: "qrcode") }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("together.add")
            Button { together.scan() } label: { Label(copy.observer.scan, systemImage: "qrcode.viewfinder") }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .accessibilityIdentifier("together.scan")
        }.iumrahCard()
    }
}

struct TogetherHomeError: View {
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    var body: some View {
        if let error = together.error {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(IumrahType.secondary).fixedSize(horizontal: false, vertical: true)
                Button(FamilySenderCopy(language: settings.language).refresh) {
                    Task { await together.refresh() }
                }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(together.loading)
            }.iumrahCard()
        }
    }
}

/// A suspended app discards the roster. Do not report revocation until
/// the next authenticated list actually omits this room or traveller.
struct TogetherHomeUnavailable: View {
    let copy: TogetherHomeCopy
    @EnvironmentObject private var together: TogetherStore

    var body: some View {
        if together.rooms.isEmpty && (together.loading || together.hasMembership) {
            ProgressView(copy.location.connecting).frame(maxWidth: .infinity).iumrahCard()
        } else {
            Text(copy.observer.locatorAccessEnded).iumrahCard()
        }
    }
}

private struct TogetherHomeRoom: View {
    let room: TogetherRoom
    let copy: TogetherHomeCopy
    let active: Bool

    @EnvironmentObject private var together: TogetherStore
    @Environment(\.scenePhase) private var scene
    @State private var leaving = false
    @State private var removing = false
    @State private var changingSound: Bool?
    @State private var sharingSheet = false
    @State private var requestingSearch = false

    private var owner: Bool { room.me == room.owner }
    private var me: TogetherMember? { room.members.first { $0.id == room.me } }
    private var others: [TogetherMember] {
        let members = room.members.filter { $0.id != room.me }
        return members.filter { $0.signal == "help" } + members.filter { $0.signal != "help" }
    }
    private var canAdd: Bool { owner && together.bookingID != nil && together.bookingID == room.bookingID }
    private var leaveTitle: String { owner ? copy.dissolve : copy.leave }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
            if !sharingSheet {
                TogetherRequestsView(soundSuspended: changingSound == false)
            }
            let hasSession = together.sharing || me?.until != nil
            if hasSession {
                TogetherHomeSharingActions(room: room, copy: copy, show: { sharingSheet = true })
            }
            if others.isEmpty && canAdd {
                TogetherHomeInvite(copy: copy)
            }
            if !others.isEmpty {
                roster
                if !hasSession {
                    TogetherHomeSharingActions(room: room, copy: copy, show: { sharingSheet = true })
                }
                tools
                TogetherHomeSignals(room: room, copy: copy)
            }
            if let me, !others.isEmpty || me.sound || changingSound != nil {
                soundPermission(me)
            }
            TogetherNotificationSettings()
            if !others.isEmpty || !canAdd {
                Button { together.scan() } label: {
                    Label(copy.observer.scan, systemImage: "qrcode.viewfinder")
                }.buttonStyle(IumrahSecondaryButtonStyle()).accessibilityIdentifier("together.scan")
            }
            Button(leaveTitle, role: .destructive) { leaving = true }
                .frame(maxWidth: .infinity, minHeight: IumrahFoundation.Size.minimumTapTarget)
                .disabled(removing)
        }
        .sheet(isPresented: $sharingSheet) { TogetherHomeSharing(roomID: room.id, sender: room.me) }
        .confirmationDialog(copy.nearby, isPresented: $requestingSearch, titleVisibility: .visible) {
            ForEach(others, id: \.id) { person in
                Button(copy.participant(person)) { find(person) }
            }
            Button(copy.sender.cancel, role: .cancel) {}
        }
        .alert(leaveTitle, isPresented: $leaving) {
            Button(leaveTitle, role: .destructive) {
                guard !removing, isCurrent else { return }
                removing = true
                Task { @MainActor in
                    _ = await together.send(.init(op: "leave", roomID: room.id))
                    removing = false
                }
            }
            Button(copy.sender.cancel, role: .cancel) {}
        } message: { Text(copy.leaveHint) }
    }

    private var isCurrent: Bool {
        guard active, scene == .active, let current = together.room?.visible(at: .now) else { return false }
        return current.id == room.id && current.me == room.me && current.owner == room.owner
    }

    private func find(_ person: TogetherMember) {
        guard isCurrent else { return }
        together.nearby(person.id)
    }

    private var roster: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            HStack {
                IumrahFoundationSectionTitle(title: copy.people)
                if canAdd {
                    Button { together.add() } label: {
                        Image(systemName: "person.badge.plus")
                            .font(.headline).frame(width: 44, height: 44)
                            .background(Color.iumrahRaisedBackground, in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel(copy.add)
                        .accessibilityIdentifier("together.add")
                }
            }
            TimelineView(.periodic(from: .now, by: active ? 15 : 3600)) { tick in
                VStack(spacing: 0) {
                    ForEach(others, id: \.id) { person in
                        if person.id != others.first?.id { Divider().padding(.leading, 56) }
                        NavigationLink {
                            TogetherHomeDetail(roomID: room.id, memberID: person.id)
                        } label: { TogetherHomePerson(member: person, copy: copy, now: max(tick.date, .now)) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, IumrahDesign.cardPadding)
        .padding(.vertical, IumrahFoundation.Space.sm)
        .iumrahSurface()
    }

    private var tools: some View {
        VStack(spacing: 0) {
            NavigationLink {
                TogetherHomeMap(roomID: room.id, focus: nil)
            } label: {
                IumrahTravelRow(title: FamilyModeCopy.locator(copy.language), symbol: "map")
            }
            Divider()
            Button {
                if others.count == 1, let person = others.first { find(person) }
                else { requestingSearch = true }
            } label: {
                IumrahTravelRow(title: copy.nearby, symbol: "dot.radiowaves.left.and.right")
            }.accessibilityIdentifier("together.nearby")
            Divider()
            NavigationLink {
                TogetherHomeMeeting(roomID: room.id)
            } label: {
                IumrahTravelRow(title: copy.meeting, subtitle: room.meeting?.label, symbol: "mappin.and.ellipse")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, IumrahDesign.cardPadding)
        .padding(.vertical, IumrahFoundation.Space.xxs)
        .iumrahSurface()
    }

    private func soundPermission(_ member: TogetherMember) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Toggle(isOn: Binding(get: { changingSound ?? member.sound }, set: { enabled in
                guard changingSound == nil, isCurrent, member.sound != enabled else { return }
                changingSound = enabled
                Task { @MainActor in
                    defer { changingSound = nil }
                    guard isCurrent else { return }
                    await together.send(.init(op: "sound", roomID: room.id, enabled: enabled))
                }
            })) {
                Text(copy.sound).font(IumrahType.cardTitle).fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
            .disabled(changingSound != nil)
            .accessibilityHint(copy.soundHint)
            .accessibilityIdentifier("together.allowSound")
            HStack(alignment: .top, spacing: IumrahFoundation.Space.xs) {
                if changingSound != nil { ProgressView().controlSize(.small) }
                Text(copy.soundHint).font(IumrahType.secondary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }.accessibilityHidden(true)
        }.iumrahCard()
    }
}

struct TogetherHomePerson: View {
    let member: TogetherMember
    let copy: TogetherHomeCopy
    let now: Date
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let needsHelp = member.signal == "help"
        let name = copy.participant(member)
        HStack(spacing: IumrahFoundation.Space.sm) {
            ZStack {
                Circle().fill(needsHelp ? Color.red : Color.iumrahRaisedBackground)
                if needsHelp {
                    Image(systemName: "hand.raised.fill").foregroundStyle(.white)
                } else {
                    Text(verbatim: name.prefix(1).uppercased()).font(.headline)
                }
            }.frame(width: 44, height: 44)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: name).font(.headline)
                if let status = copy.signal(member.signal) {
                    Text(verbatim: status + (member.signalAt.map { " · " + copy.observer.locatorTime($0) } ?? ""))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(needsHelp ? Color.red : Color.iumrahInk)
                }
                Text(copy.age(member, now: now)).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                Image(systemName: "chevron.forward").font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.iumrahMuted).accessibilityHidden(true)
            }
        }
        .padding(.vertical, IumrahFoundation.Space.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
