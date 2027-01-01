import SwiftUI
import UIKit

/// The stack owns keys only. Every destination resolves the current grant,
/// including a notification opened after a change in rights.
struct FamilyHomeSheet: View {
    let root: FamilyHomeRoute
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.dismiss) private var dismiss
    @Environment(\.familyHomeSnapshot) private var snapshot
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    var body: some View {
        NavigationStack {
            destination(root)
                .navigationDestination(for: FamilyHomeRoute.self) { route in destination(route) }
        }
        .privacySensitive()
    }

    private func destination(_ route: FamilyHomeRoute) -> some View {
        Group {
            // The support form owns its own privacy guards. Keep the draft and
            // the same request key through network and scene transitions.
            if case .care(let id) = route {
                FamilyHomeCareView(invitationID: id)
            } else if scene != .active || !family.matchesAccount(token: account.bearerToken, owner: account.iumrahID) {
                Color.clear
            } else if network.status == .offline || family.lastError != nil {
                FamilyRecipientProblem(failure: network.status == .offline ? .offline : (family.lastError ?? .unavailable)) {
                    network.refresh()
                    Task { await family.refresh() }
                }.padding()
            } else if family.verifiedAt == nil {
                ProgressView().accessibilityLabel(copy.refresh)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                        page(route)
                    }
                    .frame(maxWidth: 560).frame(maxWidth: .infinity)
                    .padding(IumrahDesign.pagePadding)
                }
                .background(Color.iumrahPageBackground)
                .refreshable { await family.refresh() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel(L10n.text("close", settings.language))
            }
        }
    }

    @ViewBuilder private func page(_ route: FamilyHomeRoute) -> some View {
        switch route {
        case .inbox:
            FamilyHomeInbox()
        case .events:
            IumrahFoundationSectionTitle(title: copy.recentEvents)
            FamilyHomeEventList(events: snapshot.recent)
        case .event(let id):
            if let event = snapshot.event(id: id), let person = snapshot.person(id: event.personID) {
                FamilyHomeEventRow(event: event, person: person, navigates: false).iumrahCard()
                if event.kind == .help || event.source == .device { FamilyMapLink(person: person) }
                NavigationLink(value: FamilyHomeRoute.person(person.id)) {
                    Label(copy.sharedTrip, systemImage: "suitcase")
                }.buttonStyle(IumrahSecondaryButtonStyle())
                FamilyCareLink(person: person)
            } else { gone }
        case .person(let id):
            if let person = snapshot.person(id: id) {
                FamilyHomePersonPicker(person: person).id(id)
            } else { gone }
        case .unavailable, .care:
            gone
        }
    }

    private var gone: some View {
        Label(copy.eventGone, systemImage: "clock.badge.exclamationmark")
            .font(IumrahType.body).frame(maxWidth: .infinity, minHeight: 100)
    }
}

private struct FamilyHomePersonPicker: View {
    let person: FamilyHomePerson
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.familyHomeSnapshot) private var snapshot
    @State private var selected: String?

    private var group: FamilyHomeTrip? {
        (snapshot.trips + snapshot.completed).first { $0.people.contains(person) }
    }

    var body: some View {
        let copy = FamilyObserverCopy(language: settings.language)
        let current = group?.people.first(where: { $0.id == selected }) ?? person
        if let group, group.people.count > 1 {
            Menu {
                ForEach(group.people) { member in
                    Button {
                        selected = member.id
                        IumrahHaptics.selection()
                    } label: {
                        Label(copy.name(member), systemImage: current.id == member.id ? "checkmark" : "person")
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "person.2")
                    Text(verbatim: group.people.map { copy.name($0) }.joined(separator: ", "))
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                }.frame(minHeight: 44)
            }
        }
        FamilyHomePersonSheet(person: current).id(current.id)
    }
}

private struct FamilyHomePersonSheet: View {
    let person: FamilyHomePerson
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    @State private var leaving = false
    @State private var failure: FamilyAccessError?

    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    var body: some View {
        IumrahFoundationSectionTitle(title: copy.name(person), subtitle: copy.phase(person))
        if let summary = FamilyTripSummary(person.item) {
            FamilySharedSections(summary: summary).id("summary." + String(person.item.revision))
            if summary.active {
                FamilyPackageActions(item: person.item)
                    .id(person.id + "." + String(person.item.revision))
            } else {
                FamilySavedPackagesLink()
            }
            FamilyTripSummaryAccess(summary: summary).id("rights." + String(person.item.revision))
            if summary.active {
                if person.item.access.allows(.location) || person.item.details?.phone != nil {
                    FamilyMapLink(person: person)
                }
                FamilyHomeOptions(person: person)
                FamilyCareLink(person: person)
            }
        }
        if let failure {
            Text(failure.message(settings.language)).font(IumrahType.secondary).foregroundStyle(.red)
        }
        Button(role: .destructive) {
            confirm = true
        } label: {
            HStack {
                if leaving { ProgressView() }
                Label(copy.leave, systemImage: "minus.circle")
            }.frame(maxWidth: .infinity, minHeight: 56)
        }
        .disabled(leaving)
        .confirmationDialog(copy.leave, isPresented: $confirm, titleVisibility: .visible) {
            Button(copy.leave, role: .destructive) { Task { await leave() } }
            Button(L10n.text("cancel", settings.language), role: .cancel) {}
        } message: { Text(copy.reconnect) }
    }

    @MainActor private func leave() async {
        guard !leaving else { return }
        leaving = true
        defer { leaving = false }
        do {
            try await family.leave(id: person.id)
            IumrahHaptics.success()
            dismiss()
        } catch {
            failure = .sanitized(error)
            IumrahHaptics.error()
            await family.refresh()
        }
    }
}

private struct FamilyCareLink: View {
    let person: FamilyHomePerson
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        if person.item.version != nil && !person.item.paused && person.item.state == "active" {
            NavigationLink(value: FamilyHomeRoute.care(person.id)) {
                Label(FamilyObserverCopy(language: settings.language).careAction, systemImage: "bubble.left.and.text.bubble.right")
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
            .accessibilityIdentifier("family.home.support")
        }
    }
}

private struct FamilyHomeEventList: View {
    let events: [FamilyHomeEvent]
    @Environment(\.familyHomeSnapshot) private var snapshot

    var body: some View {
        LazyVStack(spacing: IumrahFoundation.Space.sm) {
            ForEach(events) { event in
                NavigationLink(value: FamilyHomeRoute.event(event.id)) {
                    FamilyHomeEventRow(event: event, person: snapshot.person(id: event.personID))
                }
                .buttonStyle(.plain).iumrahCard()
            }
        }
    }
}

private struct FamilyHomeInbox: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var home: FamilyHomeRoutes
    @Environment(\.familyHomeSnapshot) private var snapshot
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var alerts = FamilyHomeAlerts.shared
    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var events: [FamilyHomeEvent] { snapshot.events.filter(\.notificationAllowed) }

    var body: some View {
        IumrahFoundationSectionTitle(title: copy.tripAlerts)
        if events.isEmpty {
            Text(copy.emptyAlerts).foregroundStyle(.secondary)
        } else {
            FamilyHomeEventList(events: events)
                .onChange(of: events, initial: true) { _, _ in alerts.readInbox(snapshot) }
        }
        ForEach(snapshot.people) { person in
            FamilyHomeOptions(person: person)
        }
        Button(copy.otherAlerts) {
            home.openOtherAlerts = true
            dismiss()
        }.buttonStyle(IumrahSecondaryButtonStyle())
    }
}

struct FamilyHomeOptions: View {
    @Environment(\.scenePhase) private var scene
    @Environment(\.openURL) private var openURL
    let person: FamilyHomePerson
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.familyHomeSnapshot) private var snapshot
    @ObservedObject private var alerts = FamilyHomeAlerts.shared
    @State private var expanded = false
    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var categories: [FamilyAlertCategory] {
        FamilyAlertCategory.allCases.filter { $0.permits(person.item) }
    }

    var body: some View {
        if !categories.isEmpty {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    ForEach(categories) { category in
                        Toggle(title(category), isOn: Binding(
                            get: { alerts.enabled(person.id, category) },
                            set: { value in
                                Task { await alerts.set(value, for: person.id, category: category, in: snapshot) }
                            }))
                            .disabled(alerts.requesting)
                            .frame(minHeight: 44)
                            .tint(Color.iumrahJourneyGreen)
                    }
                    Text(alerts.denied ? copy.alertDenied : copy.alertHint)
                        .font(IumrahType.secondary).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if alerts.denied, let url = URL(string: UIApplication.openSettingsURLString) {
                        Button(FamilyLocationCopy(language: settings.language).settings) { openURL(url) }
                            .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                    }
                }.padding(.top, IumrahFoundation.Space.xs)
            } label: {
                Label(copy.allowAlerts + " · " + copy.name(person), systemImage: "bell")
                    .font(IumrahType.body.weight(.medium))
                    .frame(minHeight: 44)
            }
            .tint(.primary).iumrahCard()
            .task(id: expanded && scene == .active) {
                if expanded, scene == .active { await alerts.checkAuthorization() }
            }
        }
    }

    private func title(_ category: FamilyAlertCategory) -> String {
        switch category {
        case .reminders: return FamilyRight.nextEvents.title(settings.language)
        case .changes: return copy.flightData
        case .messages: return FamilyRight.signals.title(settings.language)
        case .arrivals: return FamilyRight.arrivals.title(settings.language)
        }
    }
}

private struct FamilyMapLink: View {
    let person: FamilyHomePerson
    @EnvironmentObject private var home: FamilyHomeRoutes
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        Button {
            home.mapDestination = person.id
            home.sheet = nil
        } label: {
            Label(FamilyModeCopy.locator(settings.language), systemImage: "location.circle")
        }.buttonStyle(IumrahSecondaryButtonStyle())
    }
}
