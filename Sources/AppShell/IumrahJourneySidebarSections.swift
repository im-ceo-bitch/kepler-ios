import SwiftUI
import NavigationOverlayKit

/// Shared between the compact drawer and regular-width sidebar. Only authorized
/// sessions from BookingStore enter the real-trip list; preview has no payload.
struct IumrahJourneySidebarSections: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @ObservedObject private var pins = IumrahSidebarPins.shared
    @State private var error: String?
    @State private var expandedGroups: Set<IumrahSidebarGroup> = []

    private var language: AppSettingsStore.Language { settings.language }
    private var sessions: [StoredBookingSession] { bookings.journeySessions(accountToken: account.bearerToken) }
    private var snapshot: IumrahJourneySnapshot? { bookings.journeySnapshot(accountToken: account.bearerToken) }
    private var owner: String? {
        // A token without a restored identity must not fall back to guest pins.
        if account.bearerToken != nil && !account.isAuthenticated { return nil }
        return HomePersonalizationStore.owner(account)
    }
    private var index: IumrahSidebarIndex { .init(sessions.map(\.journeyCandidate)) }
    private var pinIDs: [String] { index.pinnedIDs { pins.contains($0, owner: owner) } }
    private var unpinnedGroups: [IumrahSidebarGroup] {
        index.nonemptyGroups.filter { group in index.members(of: group).contains { !pinIDs.contains($0.id) } }
    }
    private func session(_ id: String) -> StoredBookingSession? { sessions.first { $0.id == id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !sessions.isEmpty || snapshot?.syncState == .failed || snapshot?.syncState == .partial {
                Text(IumrahNavigationCopy.tripState(settings.language))
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader).padding(.horizontal, 10)
                actualSummary
            }
            if snapshot?.presentation.isPreview == true {
                Button("Вернуться к текущему состоянию", action: returnToActual)
                    .buttonStyle(IumrahSecondaryButtonStyle())
                    .accessibilityIdentifier("iumrah.sidebar.returnActual")
            }
            if !pinIDs.isEmpty {
                sectionHeading(IumrahNavigationCopy.pinned(language))
                ForEach(pinIDs, id: \.self) { id in
                    if let trip = session(id) { bookingRow(trip) }
                }
            }
            if !unpinnedGroups.isEmpty {
                sectionHeading(IumrahNavigationCopy.bookings(language))
                ForEach(unpinnedGroups, id: \.self) { group in
                    groupSection(group)
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary).accessibilityLabel(error) }
        }
        .onChange(of: account.bearerToken) { _, _ in error = nil; expandedGroups = [] }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader).padding(.horizontal, 10)
    }

    private var actualSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot?.actualPhase.map { IumrahNavigationCopy.phase(language, $0) } ?? IumrahNavigationCopy.checking(language))
                .font(.system(.headline, design: .default, weight: .bold))
            if let id = snapshot?.actualBookingID, let trip = session(id) {
                Text(tripTitle(trip)).font(.subheadline).foregroundStyle(.secondary)
                IumrahSidebarRow(IumrahNavigationCopy.openTrip(language), symbol: "arrow.forward") { selectTrip(id) }
            }
            if let snapshot, snapshot.syncState == .failed || snapshot.syncState == .partial {
                Text("Не удалось обновить все данные. Показано последнее известное состояние, если оно доступно.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Обновить состояние") {
                    Task {
                        if let token = account.bearerToken { await bookings.restoreAccountTrips(token: token) }
                        await bookings.refreshJourneyStatuses()
                    }
                }.buttonStyle(IumrahSecondaryButtonStyle())
            } else if snapshot == nil || snapshot?.syncState == .loading || snapshot?.unavailableReason == .restoring {
                Text("Синхронизация бронирований").font(.caption).foregroundStyle(.secondary)
            } else if snapshot?.unavailableReason == .unknownStatus {
                Text("Статус требует уточнения. Обратитесь в поддержку.").font(.caption).foregroundStyle(.secondary)
            } else if snapshot?.unavailableReason == .inactiveBooking {
                Text("Выбранное бронирование больше не активно.").font(.caption).foregroundStyle(.secondary)
            }
            if snapshot != nil && bookings.journeyMachine.selectedBookingID != nil && snapshot?.presentation.isPreview != true {
                Button("Выбрать актуальную автоматически") {
                    bookings.useAutomaticJourney()
                    chrome.closeSidebar()
                    chrome.navigate(to: .home)
                }.buttonStyle(IumrahSecondaryButtonStyle())
            }
        }
        .iumrahLiveInformationCard()
        .accessibilityIdentifier("iumrah.sidebar.actualSummary")
    }

    private func groupSection(_ group: IumrahSidebarGroup) -> some View {
        let members = index.members(of: group).filter { !pinIDs.contains($0.id) }
        let collapsed = !expandedGroups.contains(group)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                if collapsed { expandedGroups.insert(group) } else { expandedGroups.remove(group) }
            } label: {
                HStack {
                    Text(IumrahNavigationCopy.group(language, group)).font(.system(.subheadline, design: .default, weight: .semibold))
                    Spacer(minLength: 4)
                    Text("\(members.count)").font(.caption).foregroundStyle(.secondary)
                    Image(systemName: collapsed ? "chevron.down" : "chevron.up").font(.caption.weight(.semibold))
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            .accessibilityValue(collapsed ? "Свёрнуто" : "Развёрнуто")
            if !collapsed {
                ForEach(members, id: \.id) { member in
                    if let trip = session(member.id) { bookingRow(trip) }
                }
            }
        }
    }

    private func bookingRow(_ trip: StoredBookingSession) -> some View {
        let current = snapshot?.actualBookingID == trip.id
        let pinned = pins.contains(trip.id, owner: owner)
        return HStack(spacing: 4) {
            Button { selectTrip(trip.id) } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: trip.journeyCandidate.status.phase?.symbol ?? "suitcase")
                        .font(.system(size: 17, weight: .medium)).frame(width: 23).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tripTitle(trip)).font(.system(.subheadline, design: .default, weight: .semibold))
                        Text(tripDate(trip.booking.input.startDate)).font(.caption).foregroundStyle(.secondary)
                        Text(IumrahSidebarGroup(status: trip.journeyCandidate.status).map { IumrahNavigationCopy.group(language, $0) } ?? IumrahNavigationCopy.checking(language))
                            .font(.caption).foregroundStyle(.secondary)
                        if current { Text(IumrahNavigationCopy.currentTrip(language)).font(.caption.weight(.semibold)) }
                    }.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }.padding(.vertical, 10).frame(minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain)
            .accessibilityAddTraits(current ? .isSelected : [])
            Button {
                pins.toggle(trip.id, owner: owner, allowedIDs: Set(sessions.map(\.id)))
                IumrahHaptics.selection()
            } label: {
                Image(systemName: pinned ? "pin.fill" : "pin").font(.system(size: 17))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            .disabled(owner == nil)
            .accessibilityLabel(pinned ? "Открепить поездку" : "Закрепить поездку")
        }
        .padding(.horizontal, 8)
        .background(current ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func tripTitle(_ trip: StoredBookingSession) -> String {
        let route = trip.booking.route
        let destination = route.outboundDestination.isEmpty ? "Умра" : "\(route.originCode) → \(route.outboundDestination)"
        return trip.displayBookingNumber == "#----" ? destination : "\(destination) · \(trip.displayBookingNumber)"
    }
    private func tripDate(_ raw: String) -> String {
        let parser = DateFormatter(); parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = Calendar(identifier: .gregorian); parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: String(raw.prefix(10))) else { return "Дата уточняется" }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.timeZone = parser.timeZone; formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: date)
    }
    private func selectTrip(_ id: String) {
        guard session(id) != nil, bookings.selectJourneyBooking(id: id) else {
            error = "Поездка больше недоступна. Обновите список бронирований."; return
        }
        error = nil
        chrome.closeSidebar()
        if session(id)?.journeyCandidate.status.phase != nil {
            chrome.requestedBookingID = nil
            chrome.navigate(to: .booking)
        } else {
            chrome.openBooking(id: id, showOverview: true)
        }
    }
    private func returnToActual() {
        bookings.returnToActualJourney()
        chrome.closeSidebar()
        chrome.navigate(to: .home)
    }
}
