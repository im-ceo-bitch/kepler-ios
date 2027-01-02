import SwiftUI

struct TogetherHomeDetail: View {
    let roomID: String
    let memberID: String
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var removing = false

    private var copy: TogetherHomeCopy { .init(language: settings.language) }
    var body: some View {
        TogetherHomePage {
            if scene != .background {
                TogetherHomeError()
                if let room = together.room?.visible(at: .now), room.id == roomID,
                   let member = room.members.first(where: { $0.id == memberID && $0.id != room.me }) {
                    TogetherRequestsView()
                    IumrahFoundationSectionTitle(title: copy.participant(member))
                    TimelineView(.periodic(from: .now, by: 15)) { tick in
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                            TogetherHomeReading(person: member, copy: copy, now: max(tick.date, .now))
                            if member.visiblePoint(max(tick.date, .now)) != nil {
                                NavigationLink {
                                    TogetherHomeMap(roomID: roomID, focus: memberID)
                                } label: { Label(copy.observer.locatorCenter, systemImage: "map") }
                                .buttonStyle(IumrahPrimaryButtonStyle())
                                TogetherHomeDirections(roomID: roomID, memberID: memberID, copy: copy)
                            }
                        }.iumrahCard()
                    }
                    Button {
                        guard scene == .active, together.room?.visible(at: .now)?.id == roomID else { return }
                        together.nearby(memberID)
                    } label: {
                        Label(copy.nearby, systemImage: "dot.radiowaves.left.and.right")
                    }.buttonStyle(IumrahSecondaryButtonStyle())
                    if room.me == room.owner {
                        Button(copy.remove, role: .destructive) { confirming = true }
                            .frame(maxWidth: .infinity, minHeight: 44).disabled(removing)
                            .alert(copy.remove, isPresented: $confirming) {
                                Button(copy.remove, role: .destructive) { remove() }
                                Button(copy.sender.cancel, role: .cancel) {}
                            } message: { Text(verbatim: copy.participant(member)) }
                    }
                } else if together.error == nil {
                    TogetherHomeUnavailable(copy: copy)
                }
            }
        }
        .opacity(scene == .active ? 1 : 0)
        .accessibilityHidden(scene != .active)
        .navigationTitle(copy.people)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await together.refresh() }
    }

    private func remove() {
        guard scene == .active, !removing, let room = together.room?.visible(at: .now),
              room.id == roomID, room.me == room.owner, memberID != room.me,
              room.members.contains(where: { $0.id == memberID }) else { return }
        removing = true
        Task { @MainActor in
            if await together.send(.init(op: "remove", roomID: roomID, target: memberID)) {
                dismiss()
            }
            removing = false
        }
    }
}

struct TogetherHomeReading: View {
    let person: TogetherMember
    let copy: TogetherHomeCopy
    let now: Date
    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            if let status = copy.signal(person.signal) {
                let needsHelp = person.signal == "help"
                Label(status, systemImage: needsHelp ? "hand.raised" : "bubble.left")
                    .font(.headline).foregroundStyle(needsHelp ? Color.red : Color.iumrahInk)
                if let at = person.signalAt { Text(copy.observer.locatorTime(at)).font(IumrahType.secondary) }
                if needsHelp {
                    Text(copy.observer.locatorWarning).font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                Divider()
            }
            Label(copy.age(person, now: now), systemImage: "location").font(.headline)
            if let point = person.visiblePoint(now) {
                Text(copy.observer.locatorTime(point.measuredAt) + " · " + copy.observer.locatorAccuracy(point))
                    .font(IumrahType.secondary).foregroundStyle(.secondary)
                if let charge = point.batteryPercent, (0...100).contains(charge) {
                    let percent = (Double(charge) / 100).formatted(.percent.locale(Locale(identifier: copy.language.localeIdentifier)))
                    Text(FamilyRight.battery.title(copy.language) + " · " + percent).font(IumrahType.secondary)
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}
