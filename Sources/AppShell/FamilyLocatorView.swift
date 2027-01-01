import SwiftUI

// Keep only navigation keys and visual preferences across interruptions.
// Never retain a name, location, phone number or camera in this state.
private struct FamilyLocatorNavigation {
    var selected: String?
    var layer = FamilyLocatorMapLayer.position
    var detent = FamilyLocatorMapDetent.middle
    var hours = 24
    var showNames = true
    var showRadius = true
}

/// This tab consumes the same recipient projection and refresh loop as Home.
/// The observer never supplies a location. An invalidated scope tears down the
/// map camera, request receipts and in-memory history together.
struct FamilyLocatorView: View {
    let openInvitation: () -> Void

    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var home: FamilyHomeRoutes
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.familyHomeSnapshot) private var snapshot
    @Environment(\.scenePhase) private var scene
    @Environment(\.iumrahNavigationChromeStyle) private var chromeStyle
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @State private var navigation = FamilyLocatorNavigation()
    @State private var receipts: [FamilyLocatorReceipt.Key: FamilyLocatorReceipt] = [:]
    @ObservedObject private var alerts = FamilyHomeAlerts.shared
    @ObservedObject private var notifications = ClientNotificationCenter.shared

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var unread: Int { notifications.unreadCount + alerts.unread(in: snapshot) }

    var body: some View {
        Group {
            if scene != .active {
                Color.iumrahPageBackground
            } else if network.status == .offline || family.lastError != nil {
                ScrollView {
                    FamilyRecipientProblem(failure: network.status == .offline ? .offline : (family.lastError ?? .unavailable)) {
                        network.refresh()
                        Task { await family.refresh() }
                    }
                    .disabled(family.isLoading)
                    .padding(IumrahDesign.pagePadding)
                }
            } else if family.verifiedAt == nil || !family.matchesAccount(token: account.bearerToken, owner: account.iumrahID) {
                ProgressView().accessibilityLabel(copy.refresh)
            } else {
                FamilyLocatorWorkspace(openInvitation: openInvitation, selected: $navigation.selected,
                    layer: $navigation.layer, detent: $navigation.detent, hours: $navigation.hours,
                    showNames: $navigation.showNames, showRadius: $navigation.showRadius, receipts: $receipts)
                    .id(family.locatorIdentity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.iumrahPageBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if chromeStyle == .drawer {
                ToolbarItem(placement: .topBarLeading) {
                    Button { chrome.openSidebar() } label: { Image(systemName: "line.3.horizontal") }
                        .accessibilityLabel(copy.menu)
                }
            }
            ToolbarItem(placement: .principal) {
                Image("HeaderWordmarkLight")
                    .resizable().renderingMode(.template).scaledToFit()
                    .frame(maxWidth: 124, maxHeight: 32)
                    .foregroundStyle(.white)
                    .accessibilityLabel("iumrah")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { home.present(.inbox) } label: {
                    Image(systemName: unread > 0 ? "bell.badge" : "bell")
                }
                .accessibilityLabel(IumrahNavigationCopy.notifications(settings.language))
                .accessibilityValue(String(unread))
            }
        }
        .onChange(of: family.locatorIdentity) { _, _ in
            receipts.removeAll()
            navigation = FamilyLocatorNavigation()
        }
        .privacySensitive()
    }
}

private struct FamilyLocatorWorkspace: View {
    let openInvitation: () -> Void
    @EnvironmentObject private var home: FamilyHomeRoutes
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.familyHomeSnapshot) private var snapshot
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selected: String?
    @Binding var layer: FamilyLocatorMapLayer
    @Binding var detent: FamilyLocatorMapDetent
    @Binding var hours: Int
    @Binding var showNames: Bool
    @Binding var showRadius: Bool
    @State private var center = UUID()
    @State private var previouslyVisible = false
    @Binding var receipts: [FamilyLocatorReceipt.Key: FamilyLocatorReceipt]
    @Environment(\.dynamicTypeSize) private var typeSize

    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    var body: some View {
        // Polling cannot be relied on for permission deadlines. Also account
        // for each expiry independently of changes to the network response.
        TimelineView(.explicit(ticks)) { _ in
            let now = Date()
            let rows = snapshot.people.compactMap { FamilyLocatorMapRow($0, now: now) }
            if rows.isEmpty && selected == nil && home.focus == nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
                        Image(systemName: "location.circle").font(.largeTitle).accessibilityHidden(true)
                        IumrahFoundationSectionTitle(title: previouslyVisible ? copy.locatorAccessEnded : copy.emptyLocations,
                                                    subtitle: copy.locationInstructions)
                        if !snapshot.pending.isEmpty {
                            Label(copy.waiting, systemImage: "clock").foregroundStyle(.secondary)
                        }
                        Button(copy.open, action: openInvitation)
                            .buttonStyle(IumrahPrimaryButtonStyle())
                            .accessibilityIdentifier("family.locator.invite")
                    }
                    .iumrahCard()
                    .padding(IumrahDesign.pagePadding)
                }
                .refreshable { await family.refresh() }
            } else {
                location(rows, now: now)
            }
        }
        .onChange(of: active ? home.focus : nil, initial: true) { _, focus in
            guard let focus else { return }
            selected = focus
            layer = .position
            detent = .middle
            center = UUID()
            home.focus = nil
        }
        .onChange(of: snapshot.people.map(\.id), initial: true) { _, ids in
            if !ids.isEmpty { previouslyVisible = true }
            receipts = receipts.filter { ids.contains($0.key.id) }
        }
    }

    private var ticks: [Date] {
        guard active else { return [] }
        let now = Date()
        var dates = receipts.values.map(\.until)
        guard !snapshot.people.isEmpty else { return [] }
        for member in snapshot.people {
            if let deadline = member.item.deadline { dates.append(deadline) }
            if let end = member.item.locationUntil { dates.append(Date(timeIntervalSince1970: end / 1000)) }
            if let stamp = member.point?.measuredAt {
                let at = Date(timeIntervalSince1970: stamp / 1000)
                dates.append(at.addingTimeInterval(300))
                dates.append(at.addingTimeInterval(86400))
            }
            if let stamp = member.item.details?.signal?.at {
                dates.append(Date(timeIntervalSince1970: stamp / 1000 + 86400))
            }
        }
        // A fixed wall-clock grid prevents body invalidation from continually
        // postponing the relative time labels.
        let start = (now.timeIntervalSince1970 / 15).rounded(.down) * 15
        dates += (0...12).map { Date(timeIntervalSince1970: start + Double($0 * 15)) }
        return dates.filter { $0 > now }.sorted()
    }

    @ViewBuilder private func location(_ rows: [FamilyLocatorMapRow], now: Date) -> some View {
        let requested = home.focus ?? selected
        let current = FamilyLocatorMapRow.current(rows, requested: requested, layer: layer)
        let group = requested == nil && layer != .history
        let subjects = group ? rows : current.map { [$0] } ?? []
        let lease = active && layer == .history ? current?.historyLease(now: now) : nil
        FamilyLocatorHistory(row: current, lease: lease, hours: hours, now: now) { series in
            GeometryReader { proxy in
                FamilyLocatorCanvas(layer: layer, subjects: subjects, history: series.samples,
                                    current: current?.id, center: center, showNames: showNames,
                                    showRadius: showRadius, now: now, choose: choose)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        controls(rows, selected: current, group: group, now: now)
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        FamilyLocatorPanel(available: max(0, Double(proxy.size.height) - 60), rows: rows, current: current, layer: layer, series: series,
                            now: now, detent: $detent, hours: $hours, showNames: $showNames,
                            showRadius: $showRadius, receipts: $receipts, choose: choose,
                            openInvitation: openInvitation)
                    }
            }
        }
        .id(lease)
    }

    @ViewBuilder private func controls(_ rows: [FamilyLocatorMapRow], selected row: FamilyLocatorMapRow?,
                                      group: Bool, now: Date) -> some View {
        HStack(spacing: 8) {
            Menu {
                if rows.count > 1 || row == nil {
                    Button { choose(nil) } label: {
                        Label(copy.allPeople, systemImage: group ? "checkmark" : "person.2")
                    }
                }
                ForEach(rows) { item in
                    Button { choose(item.id) } label: {
                        Label(copy.name(item.person), systemImage: !group && item.id == row?.id ? "checkmark" : item.symbol)
                    }
                }
                Button(action: openInvitation) { Label(copy.open, systemImage: "person.badge.plus") }
            } label: {
                pill(group && rows.count > 1 ? copy.locatorAll : row.map { copy.name($0.person) } ?? copy.peopleTitle,
                     symbol: group && rows.count > 1 ? "person.2.fill" : "person.fill")
            }
            .accessibilityIdentifier("family.locator.people")
            Spacer(minLength: 0)
            Menu {
                ForEach(FamilyLocatorMapLayer.allCases, id: \.self) { mode in
                    if mode != .history || row?.permits(.history, now: now) == true {
                        Button {
                            if mode == .history { selected = row?.id }
                            layer = mode
                            if detent == .expanded { detent = .middle }
                            center = UUID()
                            IumrahHaptics.selection()
                        } label: {
                            Label(copy.locatorLayer(mode), systemImage: mode == layer ? "checkmark" : mode.symbol)
                        }
                    }
                }
            } label: {
                pill(copy.locatorLayer(layer), symbol: layer.symbol)
            }
            .accessibilityIdentifier("family.locator.layer")
            Button {
                if detent == .expanded { setDetent(.middle) }
                center = UUID()
                IumrahHaptics.selection()
            } label: {
                Image(systemName: "scope").font(.headline).frame(width: 44, height: 44)
                    .background(Color.iumrahCardBackground, in: Circle())
            }
            .accessibilityLabel(copy.locatorCenter)
            .accessibilityIdentifier("family.locator.center")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.iumrahInk)
        .shadow(color: .black.opacity(0.09), radius: 9, y: 3)
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.vertical, 8)
    }

    private func pill(_ label: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).accessibilityHidden(true)
            if !typeSize.isAccessibilitySize { Text(verbatim: label).lineLimit(1) }
            Image(systemName: "chevron.down").font(.caption2.weight(.bold)).accessibilityHidden(true)
        }
        .font(.subheadline.weight(.semibold))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 12)
        .frame(minWidth: 44, minHeight: 44)
        .background(Color.iumrahCardBackground, in: Capsule())
        .contentShape(Capsule())
        .accessibilityLabel(label)
    }

    private func choose(_ id: String?) {
        selected = id
        if layer == .history { layer = .position }
        setDetent(.middle)
        center = UUID()
        IumrahHaptics.selection()
    }

    private func setDetent(_ level: FamilyLocatorMapDetent) {
        withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.entrance) { detent = level }
    }
}

extension FamilyLocatorMapLayer {
    var symbol: String {
        switch self {
        case .position: return "location"
        case .plan: return "map"
        case .history: return "clock"
        }
    }
}

extension FamilyLocatorMapRow {
    var symbol: String {
        switch status {
        case .recent: return "location.fill"
        case .stale: return "clock"
        case .paused: return "pause.circle"
        case .closed: return "lock"
        case .unavailable: return "location.slash"
        }
    }
}
