import SwiftUI
import MapKit

/// Only this layer fetches history. Its parent uses the current location lease
/// as the view identity. Switching tabs, invalidation or losing the last fix
/// removes the whole state before a new response can be displayed.
struct FamilyLocatorHistory<Content: View>: View {
    let row: FamilyLocatorMapRow?
    let lease: FamilyLocatorMapLease?
    let hours: Int
    let now: Date
    @ViewBuilder let content: (FamilyLocatorSeries) -> Content
    @EnvironmentObject private var family: FamilyAccessStore
    @State private var samples: [FamilySharedPoint] = []
    @State private var failure: FamilyAccessError?
    @State private var loading = false
    @State private var retry = 0

    private struct Request: Equatable {
        let lease: FamilyLocatorMapLease
        let minute: Double
        let retry: Int
    }
    private var request: Request? {
        guard let lease, let point = row?.point else { return nil }
        return Request(lease: lease, minute: floor(point.measuredAt / 60_000), retry: retry)
    }

    var body: some View {
        let instant = max(now, Date())
        let valid = lease != nil && row?.historyLease(now: instant) == lease && failure == nil
        let series = valid ? row?.samples(samples, hours: hours, now: instant) ?? [] : []
        content(.init(samples: series, loading: loading, failure: failure, retry: { retry += 1 }))
            .task(id: request) {
                guard let row, let lease, row.historyLease(now: Date()) == lease else { return }
                loading = true
                do {
                    let points = try await family.history(for: row.item)
                    guard !Task.isCancelled, row.historyLease(now: Date()) == lease else { return }
                    samples = row.samples(points, hours: 24, now: Date())
                    failure = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    samples.removeAll()
                    failure = .sanitized(error)
                }
                loading = false
            }
            .task(id: samples.first?.measuredAt) {
                guard let first = samples.first else { return }
                let remaining = first.measuredAt / 1000 + 86_400 - Date().timeIntervalSince1970
                if remaining > 0 {
                    do { try await Task.sleep(for: .seconds(remaining + 0.05)) } catch { return }
                }
                guard !Task.isCancelled else { return }
                let instant = Date()
                samples.removeAll { !$0.usable(at: instant) }
            }
    }
}

struct FamilyLocatorSeries {
    let samples: [FamilySharedPoint]
    let loading: Bool
    let failure: FamilyAccessError?
    let retry: () -> Void
}

struct FamilyLocatorCanvas: View {
    let layer: FamilyLocatorMapLayer
    let subjects: [FamilyLocatorMapRow]
    let history: [FamilySharedPoint]
    let current: String?
    let center: UUID
    let showNames: Bool
    let showRadius: Bool
    let now: Date
    let choose: (String?) -> Void
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var camera = MapCameraPosition.region(FamilyLocatorMapBounds.overview.region)
    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    private struct Frame: Equatable {
        let center: UUID
        let visible: [String]
        let bounds: FamilyLocatorMapBounds?
    }
    @State private var prepared = false

    private struct Stop: Identifiable {
        let id: String
        let owner: String
        let value: FamilyLocatorPlace
    }

    private var stops: [Stop] {
        guard layer == .plan else { return [] }
        return subjects.flatMap { row in
            row.places.map {
                Stop(id: row.id + "/" + $0.kind + "/" + $0.code, owner: row.id, value: $0)
            }
        }
    }

    private var positions: [FamilyLocatorMapRow] {
        layer == .position ? subjects.filter { $0.point != nil } : []
    }

    private var bounds: FamilyLocatorMapBounds? {
        switch layer {
        case .position: return .fit(positions.compactMap { $0.point.map { FamilyLocatorMapAnchor($0) } })
        case .plan: return .fit(stops.map { .init($0.value) })
        case .history: return .fit(history.map { .init($0) })
        }
    }

    /// Even if the user has zoomed away, a removed person or a withdrawn
    /// component must no longer determine the visible map region.
    private var visibleSources: [String] {
        switch layer {
        case .position: return positions.map { $0.id + "/" + String($0.item.revision) }.sorted()
        case .plan: return stops.map(\.id).sorted()
        case .history: return history.first.map { [String($0.measuredAt)] } ?? []
        }
    }

    var body: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(positions) { row in
                if let point = row.point {
                    if showRadius {
                        MapCircle(center: point.mapCoordinate, radius: max(1, point.accuracyMeters))
                            .foregroundStyle(tint(row).opacity(0.12))
                            .stroke(tint(row).opacity(0.35), lineWidth: 1)
                    }
                    Annotation(copy.name(row.person), coordinate: point.mapCoordinate) {
                        personPin(row)
                    }
                    .annotationTitles(.hidden)
                }
            }
            ForEach(stops) { stop in
                Annotation(copy.locatorStop(stop.value), coordinate: CLLocationCoordinate2D(
                    latitude: stop.value.latitude, longitude: stop.value.longitude)) {
                    Button { choose(stop.owner) } label: {
                        Image(systemName: stop.value.mapSymbol)
                            .font(.headline).foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.indigo, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white, lineWidth: 2))
                            .shadow(color: .black.opacity(0.16), radius: 5, y: 3)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(copy.locatorLayer(.plan) + " · " + copy.locatorStop(stop.value))
                }
            }
            if layer == .history {
                ForEach(FamilyLocatorMapTrail.dots(history), id: \.measuredAt) { sample in
                    Annotation(copy.locatorTime(sample.measuredAt), coordinate: sample.mapCoordinate) {
                        Circle().fill(Color.blue)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(.white, lineWidth: 1.5))
                            .accessibilityLabel(copy.locatorTime(sample.measuredAt) + " · " + copy.locatorAccuracy(sample))
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }
        .onAppear {
            guard !prepared else { return }
            prepared = true
            fit(animated: false)
        }
        .onChange(of: Frame(center: center, visible: visibleSources, bounds: bounds)) { previous, next in
            if previous.center != next.center {
                fit(animated: true)
            } else if next.bounds == nil || !Set(previous.visible).isSubset(of: Set(next.visible)) {
                fit(animated: false)
            } else if !camera.positionedByUser {
                fit(animated: true)
            }
        }
        .accessibilityIdentifier("family.locator.map")
    }

    private func fit(animated: Bool) {
        let value = bounds ?? .overview
        withAnimation(animated && !reduceMotion ? .easeInOut(duration: 0.38) : nil) {
            camera = .region(value.region)
        }
    }

    private func tint(_ row: FamilyLocatorMapRow) -> Color {
        if row.signal?.kind == "help" { return .red }
        return row.status == .stale ? .gray : .iumrahJourneyGreen
    }

    private func personPin(_ row: FamilyLocatorMapRow) -> some View {
        let name = copy.name(row.person)
        return Button { choose(row.id) } label: {
            ZStack {
                Text(verbatim: String(name.prefix(1)).uppercased())
                    .font(.headline.bold()).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(tint(row), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: row.id == current ? 3 : 2))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                if row.signal?.kind == "help" || row.status == .stale {
                    Image(systemName: row.signal?.kind == "help" ? "exclamationmark" : "clock.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .frame(width: 19, height: 19)
                        .background(Color.black, in: Circle())
                        .offset(x: 15, y: -15)
                }
            }
            .frame(width: 46, height: 46)
            .overlay(alignment: .top) {
                if showNames {
                    Text(verbatim: name)
                        .font(.caption.weight(.semibold)).lineLimit(1)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.iumrahCardBackground, in: Capsule())
                        .frame(width: 120).offset(y: 48)
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name + " · " + copy.locatorAge(row, now: now))
        .accessibilityIdentifier("family.locator.person")
    }
}

private extension FamilyLocatorMapBounds {
    var region: MKCoordinateRegion {
        .init(center: .init(latitude: latitude, longitude: longitude),
              span: .init(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta))
    }
}

private extension FamilySharedPoint {
    var mapCoordinate: CLLocationCoordinate2D {
        .init(latitude: latitude, longitude: longitude)
    }
}

extension FamilyLocatorPlace {
    var mapSymbol: String {
        switch kind {
        case "hotel": return "bed.double.fill"
        case "airport": return "airplane"
        default: return "building.2.fill"
        }
    }
}
