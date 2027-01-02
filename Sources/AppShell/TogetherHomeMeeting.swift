import SwiftUI
import MapKit

struct TogetherHomeMeeting: View {
    let roomID: String
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    private var copy: TogetherHomeCopy { .init(language: settings.language) }

    var body: some View {
        TogetherHomePage {
            if scene != .background {
                TogetherHomeError()
                if let room = together.room?.visible(at: .now), room.id == roomID {
                    // A newer point from another member replaces any outdated draft.
                    TogetherMeetingEditor(room: room, copy: copy).id(room.meeting?.at)
                } else if together.error == nil {
                    TogetherHomeUnavailable(copy: copy)
                }
            }
        }
        .opacity(scene == .active ? 1 : 0)
        .accessibilityHidden(scene != .active)
        .navigationTitle(copy.meeting)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct TogetherMeetingEditor: View {
    let room: TogetherRoom
    let copy: TogetherHomeCopy
    @EnvironmentObject private var together: TogetherStore
    @Environment(\.scenePhase) private var scene
    @StateObject private var position = TogetherHomePosition()
    @State private var edit = false
    @State private var label = ""
    @State private var draft: CLLocationCoordinate2D?
    @State private var usingFix = false
    @State private var camera = MapCameraPosition.region(FamilyLocatorMapBounds.overview.togetherRegion)
    @State private var saving = false
    private var editing: Bool { edit || room.meeting == nil }
    private var cleanLabel: String {
        FamilySenderPolicy.cleanLabel(label).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var action: String { room.meeting == nil ? copy.setMeeting : copy.editMeeting }
    private var availableLocations: Set<String> {
        Set(room.members.filter { $0.visiblePoint(.now) != nil }.map(\.id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            if editing {
                Text(copy.choosePoint).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            map
            if editing {
                TogetherHomeLocate(copy: copy, title: copy.usePosition, position: position)
                if let fix = position.fix {
                    Text(copy.observer.locatorAccuracy(fix)).font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                TextField(copy.meetingLabel, text: $label, axis: .vertical)
                    .lineLimit(1...3)
                    .iumrahField()
                    .accessibilityIdentifier("together.meeting.description")
                    .onChange(of: label) { _, value in
                        let cleaned = FamilySenderPolicy.cleanLabel(value)
                        if value != cleaned { label = cleaned }
                    }
                Button(action: save) {
                    if saving { ProgressView().tint(Color.iumrahPrimaryButtonText) }
                    else { Label(action, systemImage: "mappin.and.ellipse") }
                }.buttonStyle(IumrahPrimaryButtonStyle())
                    .disabled(draft == nil || cleanLabel.isEmpty || position.locating)
                    .accessibilityLabel(action)
                    .accessibilityIdentifier("together.meeting.save")
                if room.meeting != nil {
                    Button(copy.sender.cancel) { edit = false; restore() }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else if let meeting = room.meeting {
                IumrahFoundationSectionTitle(title: meeting.label, subtitle: copy.observer.locatorTime(meeting.at))
                TogetherHomeDirections(roomID: room.id, copy: copy)
                Button(copy.editMeeting) { edit = true }.frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .iumrahCard()
        .disabled(saving)
        .onAppear { restore() }
        .onDisappear { position.reset() }
        .onChange(of: position.fix) { _, fix in
            guard editing else { return }
            guard let fix else {
                if usingFix { usingFix = false; draft = nil; center() }
                return
            }
            usingFix = true
            draft = fix.togetherCoordinate
            camera = .region((FamilyLocatorMapBounds.fit([.init(fix)]) ?? .overview).togetherRegion)
        }
        .onChange(of: availableLocations) { old, current in
            if room.meeting == nil, !old.isSubset(of: current) { center() }
        }
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                if let draft {
                    Marker(copy.meeting, systemImage: "flag.fill", coordinate: draft).tint(.indigo)
                }
            }
            .mapStyle(.standard(elevation: .flat, showsTraffic: false))
            .onTapGesture(coordinateSpace: .local) { tap in
                guard editing, scene == .active, let coordinate = proxy.convert(tap, from: .local),
                      CLLocationCoordinate2DIsValid(coordinate) else { return }
                usingFix = false
                position.reset()
                draft = coordinate
                IumrahHaptics.selection()
            }
        }
        .frame(height: 310)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHint(editing ? copy.choosePoint : copy.meeting)
        .accessibilityIdentifier("together.meeting.map")
    }

    private func restore() {
        usingFix = false
        position.reset()
        draft = room.meeting?.coordinate
        label = room.meeting?.label ?? ""
        center()
    }

    private func center() {
        if let draft {
            let pin = FamilyLocatorMapAnchor(FamilyLocatorPlace(kind: "meeting", code: "",
                latitude: draft.latitude, longitude: draft.longitude))
            camera = .region((FamilyLocatorMapBounds.fit([pin]) ?? .overview).togetherRegion)
        } else if let meeting = room.meeting {
            camera = .region((FamilyLocatorMapBounds.fit([meeting.mapAnchor]) ?? .overview).togetherRegion)
        } else {
            let anchors = room.members.compactMap { member -> FamilyLocatorMapAnchor? in
                guard let point = member.visiblePoint(.now) else { return nil }
                return FamilyLocatorMapAnchor(point)
            }
            camera = .region((FamilyLocatorMapBounds.fit(anchors) ?? .overview).togetherRegion)
        }
    }

    private func save() {
        guard scene == .active, !saving, let point = draft, CLLocationCoordinate2DIsValid(point),
              !cleanLabel.isEmpty, let current = together.room?.visible(at: .now),
              current.id == room.id, current.me == room.me, current.meeting == room.meeting else { return }
        if usingFix {
            guard let fix = position.fix, Date.now.timeIntervalSince1970 - fix.measuredAt / 1_000 < 120 else { return }
        }
        let request = TogetherCommand(op: "meeting", roomID: room.id, label: cleanLabel,
                                      latitude: point.latitude, longitude: point.longitude)
        saving = true
        Task { @MainActor in
            if await together.send(request) { IumrahHaptics.success() } else { IumrahHaptics.error() }
            saving = false
        }
    }
}
