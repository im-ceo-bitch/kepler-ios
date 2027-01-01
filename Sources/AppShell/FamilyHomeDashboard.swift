import SwiftUI

struct FamilyHomeDashboard: View {
    let snapshot: FamilyHomeSnapshot
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var home: FamilyHomeRoutes
    @EnvironmentObject private var chrome: AppChromeStore
    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
            ForEach(snapshot.help) { event in eventCard(event) }
            if !snapshot.people.isEmpty {
                FamilyHomeRail(items: snapshot.people) { person in
                    personCard(person)
                }
            }
            if !snapshot.trips.isEmpty {
                group(copy.activeTrips, trips: snapshot.trips)
            }
            if let event = snapshot.next {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    IumrahFoundationSectionTitle(title: copy.upNext)
                    eventCard(event)
                }
            }
            if !snapshot.recent.isEmpty {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    HStack {
                        IumrahFoundationSectionTitle(title: copy.recentEvents)
                        Spacer(minLength: 0)
                        if snapshot.recent.count > 3 {
                            Button { home.present(.events) } label: {
                                Image(systemName: "list.bullet").frame(width: 44, height: 44)
                            }.accessibilityLabel(copy.recentEvents)
                        }
                    }
                    VStack(spacing: IumrahFoundation.Space.md) {
                        ForEach(snapshot.recent.prefix(3)) { event in
                            if event.id != snapshot.recent.first?.id { Divider() }
                            eventButton(event)
                        }
                    }.iumrahCard()
                }
            }
            if !snapshot.completed.isEmpty {
                group(copy.pastTrips, trips: snapshot.completed)
            }
        }
        .privacySensitive()
    }

    private func personCard(_ person: FamilyHomePerson) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            Button { home.present(.person(person.id)) } label: {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: copy.name(person)).font(IumrahType.cardTitle)
                            .lineLimit(2).truncationMode(.tail)
                        Spacer(minLength: 0)
                        FamilyHomeChevron()
                    }
                    Text(copy.phase(person)).font(IumrahType.body)
                        .fixedSize(horizontal: false, vertical: true)
                    if let progress = copy.progress(person) {
                        Text(progress).font(IumrahType.secondary).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("family.home.person")
            if let point = person.point {
                Divider()
                Button {
                    IumrahHaptics.selection()
                    home.focus = person.id
                    chrome.currentTab = .booking
                } label: {
                    HStack(spacing: IumrahFoundation.Space.xs) {
                        Image(systemName: "location.circle.fill").font(.title2)
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                            Text(copy.lastFix).font(IumrahType.secondary.weight(.medium))
                            Text(Date(timeIntervalSince1970: point.measuredAt / 1000), style: .relative)
                                .environment(\.locale, Locale(identifier: settings.language.localeIdentifier))
                                .font(IumrahType.secondary).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        FamilyHomeChevron()
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(FamilyModeCopy.locator(settings.language))
                .accessibilityIdentifier("family.home.point")
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .iumrahCard()
    }

    private func group(_ title: String, trips: [FamilyHomeTrip]) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahFoundationSectionTitle(title: title)
            FamilyHomeRail(items: trips) { trip in
                let person = trip.primary
                let item = person.item
                Button { home.present(.person(person.id)) } label: {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: trip.people.count > 1 ? "person.2" : "suitcase")
                            Text(verbatim: trip.people.map { copy.name($0) }.joined(separator: ", "))
                                .font(IumrahType.body.weight(.semibold)).lineLimit(2)
                            Spacer(minLength: 0)
                            FamilyHomeChevron()
                        }
                        if let route = item.details?.route, !route.isEmpty {
                            Text(verbatim: route.reduce(into: [String]()) {
                                if $0.last != $1 { $0.append($1) }
                            }.joined(separator: " → "))
                            .font(IumrahType.cardTitle)
                            .environment(\.layoutDirection, .leftToRight)
                        }
                        if let dates = copy.travelDates(item) {
                            Text(dates).font(IumrahType.secondary).foregroundStyle(.secondary)
                        }
                        if let state = item.tripStatus {
                            Text(copy.tripStatus(state)).font(IumrahType.body.weight(.medium))
                        } else if item.details?.route == nil {
                            Text(copy.phase(person)).font(IumrahType.body)
                        .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .iumrahCard()
                .accessibilityIdentifier(item.state == "completed" ? "family.home.completed" : "family.home.active")
            }
        }
    }

    private func eventCard(_ event: FamilyHomeEvent) -> some View {
        eventButton(event).iumrahCard()
    }

    private func eventButton(_ event: FamilyHomeEvent) -> some View {
        Button { home.present(.event(event.id)) } label: {
            FamilyHomeEventRow(event: event, person: snapshot.person(id: event.personID))
        }.buttonStyle(.plain)
    }
}

private struct FamilyHomeRail<Item: Identifiable, Content: View>: View {
    let items: [Item]
    @ViewBuilder let content: (Item) -> Content
    @Environment(\.dynamicTypeSize) private var size
    @State private var position: Item.ID?

    var body: some View {
        if let only = items.first, items.count == 1 {
            content(only)
        } else {
            ScrollView(.horizontal) {
                // HStack's ideal height comes from the tallest intrinsic cell.
                // Each child accepts that height before its card is painted.
                HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
                    ForEach(items) { item in
                        content(item)
                            .containerRelativeFrame(.horizontal) { width, _ in
                                size.isAccessibilitySize ? width : min(340, width * 0.84)
                            }
                            .id(item.id)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $position)
        }
    }
}

struct FamilyHomeChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary).accessibilityHidden(true)
    }
}

struct FamilyHomeEventRow: View {
    let event: FamilyHomeEvent
    let person: FamilyHomePerson?
    var navigates = true
    @EnvironmentObject private var settings: AppSettingsStore
    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    var body: some View {
        HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
            Image(systemName: event.symbol).font(.title3)
                .foregroundStyle(event.kind == .help ? Color.red : Color.primary)
                .frame(width: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                if let person {
                    Text(verbatim: copy.name(person)).font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                Text(copy.title(event)).font(IumrahType.cardTitle)
                let context = copy.eventContext(event)
                if !context.isEmpty { Text(verbatim: context).font(IumrahType.body) }
                Text(copy.source(event)).font(IumrahType.secondary.weight(.semibold))
                Text(copy.eventTime(event, zone: event.zone)).font(IumrahType.secondary.monospacedDigit())
                if let local = event.observerZone {
                    Text(copy.yourTime + " · " + copy.eventTime(event, zone: local))
                        .font(IumrahType.secondary.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if navigates { FamilyHomeChevron() }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("family.event." + event.kind.rawValue)
    }
}
