import SwiftUI
import NavigationOverlayKit

/// Shared between the compact drawer and regular-width sidebar. Only authorized
/// sessions from BookingStore enter the real-trip list; preview has no payload.
struct IumrahJourneySidebarSections: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var pins = IumrahSidebarPins.shared
    @State private var error: String?
    @State private var collapsedGroups: Set<IumrahSidebarGroup> = []

    private var sessions: [StoredBookingSession] { bookings.journeySessions(accountToken: account.bearerToken) }
    private var snapshot: IumrahJourneySnapshot? { bookings.journeySnapshot(accountToken: account.bearerToken) }
    private var owner: String? {
        // A token without a restored identity must not fall back to guest pins.
        if account.bearerToken != nil && !account.isAuthenticated { return nil }
        return HomePersonalizationStore.owner(account)
    }
    private var index: IumrahSidebarIndex { .init(sessions.map(\.journeyCandidate)) }
    private var pinIDs: [String] { index.pinnedIDs { pins.contains($0, owner: owner) } }
    private func session(_ id: String) -> StoredBookingSession? { sessions.first { $0.id == id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().padding(.top, 16)
            OverlaySidebarHeading("Состояние поездки", weight: .semibold)
            actualSummary
            ForEach(IumrahJourneyPhase.bookingPhases, id: \.self) { phase in phaseRow(phase) }
            if snapshot?.presentation.isPreview == true {
                Button("Вернуться к текущему состоянию", action: returnToActual)
                    .buttonStyle(IumrahSecondaryButtonStyle())
                    .accessibilityIdentifier("iumrah.sidebar.returnActual")
            }
            Divider().padding(.top, 12)
            if !pinIDs.isEmpty {
                OverlaySidebarHeading("Закреплённое", weight: .semibold)
                ForEach(pinIDs, id: \.self) { id in
                    if let trip = session(id) { bookingRow(trip) }
                }
            }
            if !index.nonemptyGroups.isEmpty {
                OverlaySidebarHeading("Мои бронирования", weight: .semibold)
                ForEach(index.nonemptyGroups, id: \.self) { group in
                    groupSection(group)
                }
            } else if snapshot?.actualPhase == .discovery {
                Text("Пока нет бронирований").font(.subheadline).foregroundStyle(.secondary)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary).accessibilityLabel(error) }
        }
        .onChange(of: account.bearerToken) { _, _ in error = nil; collapsedGroups = [] }
    }

    private var actualSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Текущее состояние").font(.system(.caption, design: .rounded, weight: .medium)).foregroundStyle(.secondary)
            Text(snapshot?.actualPhase?.title ?? "Уточняем состояние")
                .font(.system(.headline, design: .rounded, weight: .bold))
            if let id = snapshot?.actualBookingID, let trip = session(id) {
                Text(tripTitle(trip)).font(.subheadline).foregroundStyle(.secondary)
                Button("Открыть поездку") { selectTrip(id) }.buttonStyle(IumrahPrimaryButtonStyle())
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

    private func phaseRow(_ phase: IumrahJourneyPhase) -> some View {
        let actual = snapshot?.actualPhase == phase
        let preview = snapshot?.previewPhase == phase
        let selected = preview || (actual && snapshot?.presentation.isPreview != true)
        let surface = colorScheme == .dark ? Color.white : Color.iumrahSignatureBlack
        let ink = colorScheme == .dark ? Color.black : Color.white
        return Button {
            // The status list is always a demo selector, including the phase
            // which happens to match the real booking. Return is a separate CTA.
            bookings.showJourneyPreview(phase)
            chrome.closeSidebar()
            IumrahHaptics.selection()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: phase.symbol).font(.system(size: 20, weight: .medium))
                    .frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(phase.title).font(.system(.subheadline, design: .rounded, weight: selected ? .bold : .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    if actual { Text("Фактическое состояние").font(.caption) }
                    if preview { Text("Демонстрационный режим").font(.caption) }
                }
                Spacer(minLength: 4)
                if selected { Image(systemName: "checkmark").font(.caption.weight(.bold)).accessibilityHidden(true) }
            }
            .foregroundStyle(selected ? ink : Color.primary)
            .padding(.horizontal, 12).padding(.vertical, selected ? 15 : 10)
            .frame(minHeight: 48)
            .background(selected ? surface : Color.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Открыть демонстрационный режим")
        .accessibilityIdentifier("iumrah.sidebar.phase.\(phase.rawValue)")
    }

    private func groupSection(_ group: IumrahSidebarGroup) -> some View {
        let members = index.members(of: group)
        let collapsed = collapsedGroups.contains(group)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                if collapsed { collapsedGroups.remove(group) } else { collapsedGroups.insert(group) }
            } label: {
                HStack {
                    Text(group.title).font(.system(.subheadline, design: .rounded, weight: .semibold))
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
                        Text(tripTitle(trip)).font(.system(.subheadline, design: .rounded, weight: .semibold))
                        Text(tripDate(trip.booking.input.startDate)).font(.caption).foregroundStyle(.secondary)
                        Text(IumrahSidebarGroup(status: trip.journeyCandidate.status)?.title ?? "Статус уточняется")
                            .font(.caption).foregroundStyle(.secondary)
                        if current { Text("Текущая поездка").font(.caption.weight(.semibold)) }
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
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "ru_RU")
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
            chrome.navigate(to: .home)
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
