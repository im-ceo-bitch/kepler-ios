import SwiftUI
import MapKit

struct TogetherHomeMap: View {
    let roomID: String
    let focus: String?
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    private var copy: TogetherHomeCopy { .init(language: settings.language) }

    var body: some View {
        Group {
            if scene != .background {
                if let room = together.room?.visible(at: .now), room.id == roomID {
                    TimelineView(.periodic(from: .now, by: 15)) { tick in
                        TogetherHomeCanvas(room: room, copy: copy, now: max(tick.date, .now), focus: focus)
                    }
                } else if together.error != nil {
                    TogetherHomePage { TogetherHomeError() }
                } else {
                    TogetherHomeUnavailable(copy: copy).padding(IumrahDesign.pagePadding)
                }
            } else {
                Color.iumrahPageBackground
            }
        }
        .opacity(scene == .active ? 1 : 0)
        .accessibilityHidden(scene != .active)
        .navigationTitle(FamilyModeCopy.locator(copy.language))
        .navigationBarTitleDisplayMode(.inline)
        .privacySensitive()
    }
}

private struct TogetherHomeCanvas: View {
    let room: TogetherRoom
    let copy: TogetherHomeCopy
    let now: Date
    let focus: String?
    @EnvironmentObject private var together: TogetherStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var selected: String?
    @State private var camera = MapCameraPosition.region(FamilyLocatorMapBounds.overview.togetherRegion)
    @State private var prepared = false
    @StateObject private var position = TogetherHomePosition()

    private var people: [TogetherMember] {
        room.members.filter { $0.id != room.me && $0.visiblePoint(now) != nil }
    }
    private var current: TogetherMember? { people.first { $0.id == selected } }
    private var mine: FamilySharedPoint? {
        guard let fix = position.fix, now.timeIntervalSince1970 * 1000 - fix.measuredAt < 120_000 else { return nil }
        return fix
    }
    private struct Viewport: Equatable {
        let members: Set<String>
        let meeting, fix: Double?
        let bounds: FamilyLocatorMapBounds
    }
    private var viewport: Viewport {
        Viewport(members: Set(people.map(\.id)), meeting: room.meeting?.at, fix: mine?.measuredAt, bounds: bounds)
    }
    private var bounds: FamilyLocatorMapBounds {
        let focusID = current?.id
        var anchors = people.compactMap { person -> FamilyLocatorMapAnchor? in
            guard focusID == nil || person.id == focusID, let point = person.visiblePoint(now) else { return nil }
            return FamilyLocatorMapAnchor(point)
        }
        if focusID == nil, let pin = room.meeting { anchors.append(pin.mapAnchor) }
        if let mine { anchors.append(.init(mine)) }
        return .fit(anchors) ?? .overview
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                map.frame(maxWidth: .infinity, maxHeight: .infinity)
                ScrollView {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                        TogetherHomeError()
                        if !people.isEmpty { picker }
                        if let current {
                            TogetherHomeReading(person: current, copy: copy, now: now)
                            TogetherHomeDirections(roomID: room.id, memberID: current.id, copy: copy)
                            Button {
                                guard scene == .active, together.room?.visible(at: .now)?.id == room.id else { return }
                                together.nearby(current.id)
                            } label: {
                                Label(copy.nearby, systemImage: "dot.radiowaves.left.and.right")
                            }.buttonStyle(IumrahPrimaryButtonStyle())
                        } else {
                            if people.isEmpty {
                                IumrahFoundationSectionTitle(title: copy.observer.emptyLocations,
                                                             subtitle: copy.observer.locationInstructions)
                            }
                            if let meeting = room.meeting {
                                NavigationLink {
                                    TogetherHomeMeeting(roomID: room.id)
                                } label: {
                                    IumrahTravelRow(title: copy.meeting, subtitle: meeting.label, symbol: "mappin.and.ellipse")
                                }.buttonStyle(.plain)
                            }
                        }
                        TogetherHomeLocate(copy: copy, title: copy.myPosition, position: position)
                        if let mine {
                            Text(copy.observer.locatorTime(mine.measuredAt) + " · " + copy.observer.locatorAccuracy(mine))
                                .font(IumrahType.secondary).foregroundStyle(.secondary)
                        }
                        if together.sharing { TogetherHomeStop(copy: copy) }
                    }
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .padding(IumrahDesign.pagePadding)
                }
                .frame(height: min(335, geometry.size.height * 0.43))
                .background(Color.iumrahCardBackground)
            }
        }
        .onAppear {
            guard !prepared else { return }
            prepared = true
            selected = people.first(where: { $0.id == focus })?.id
            center(animated: false)
        }
        .onChange(of: viewport) { old, new in
            if current == nil { selected = nil }
            // Never animate through a withdrawn location. New measurements
            // respect a manually panned camera unless the user requested a fix.
            let removed = !old.members.isSubset(of: new.members) || (old.meeting != nil && old.meeting != new.meeting)
            if removed || old.fix != new.fix { center(animated: false) }
            else if !camera.positionedByUser { center(animated: true) }
        }
        .onDisappear { position.reset() }
    }

    private var picker: some View {
        HStack(spacing: IumrahFoundation.Space.sm) {
            Menu {
                Button(copy.observer.locatorAll) { select(nil) }
                ForEach(people) { person in
                    Button(copy.participant(person)) { select(person.id) }
                }
            } label: {
                HStack {
                    Text(verbatim: current.map { copy.participant($0) } ?? copy.observer.locatorAll)
                        .font(IumrahType.cardTitle).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.up.chevron.down").font(.subheadline).accessibilityHidden(true)
                }.frame(minHeight: 44)
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
            Button { center(animated: true) } label: {
                Image(systemName: "scope").font(.title3).frame(width: 44, height: 44)
                    .background(Color.iumrahRaisedBackground, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel(copy.observer.locatorCenter)
        }
    }

    private var map: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(people) { person in
                if let point = person.visiblePoint(now) {
                    MapCircle(center: point.togetherCoordinate, radius: max(1, point.accuracyMeters))
                        .foregroundStyle(tint(person).opacity(0.12))
                        .stroke(tint(person).opacity(0.32), lineWidth: 1)
                    Annotation(copy.participant(person), coordinate: point.togetherCoordinate) {
                        pin(person)
                    }
                }
            }
            if let meeting = room.meeting {
                Marker(meeting.label, systemImage: "flag.fill", coordinate: meeting.coordinate).tint(.indigo)
            }
            if let mine {
                MapCircle(center: mine.togetherCoordinate, radius: max(1, mine.accuracyMeters))
                    .foregroundStyle(Color.blue.opacity(0.13))
                Marker(copy.mine, systemImage: "location.fill", coordinate: mine.togetherCoordinate).tint(.blue)
            }
        }
        .mapStyle(.standard(elevation: .flat, showsTraffic: false))
        .mapControls { MapCompass() }
        .accessibilityIdentifier("together.map")
    }

    private func tint(_ person: TogetherMember) -> Color {
        if person.signal == "help" { return .red }
        guard let point = person.visiblePoint(now), now.timeIntervalSince1970 * 1000 - point.measuredAt < 300_000
        else { return .gray }
        return .iumrahJourneyGreen
    }

    private func pin(_ person: TogetherMember) -> some View {
        Button { select(person.id) } label: {
            ZStack {
                Circle().fill(tint(person)).overlay(Circle().stroke(.white, lineWidth: selected == person.id ? 4 : 2))
                if person.signal == "help" {
                    Image(systemName: "hand.raised.fill").foregroundStyle(.white)
                } else {
                    Text(verbatim: copy.participant(person).prefix(1).uppercased())
                        .font(.headline.bold()).foregroundStyle(.white)
                }
            }
            .frame(width: 44, height: 44)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel([copy.participant(person), copy.signal(person.signal), copy.age(person, now: now)]
            .compactMap { $0 }.joined(separator: " · "))
        .accessibilityAddTraits(selected == person.id ? .isSelected : [])
    }

    private func select(_ id: String?) {
        guard scene == .active, id == nil || people.contains(where: { $0.id == id }) else { return }
        selected = id
        IumrahHaptics.selection()
        center(animated: true)
    }

    private func center(animated: Bool) {
        withAnimation(animated && !reduced ? .easeInOut(duration: 0.35) : nil) {
            camera = .region(bounds.togetherRegion)
        }
    }
}
