import SwiftUI

private enum IumrahTripsHistoryScope: String, CaseIterable, Identifiable {
    case active
    case past
    var id: String { rawValue }
}

struct IumrahTripsHistoryView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let sessions: [StoredBookingSession]
    @State private var scope: IumrahTripsHistoryScope

    init(sessions: [StoredBookingSession], initialScopePast: Bool = false) {
        self.sessions = sessions
        _scope = State(initialValue: initialScopePast ? .past : .active)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Picker("", selection: $scope) {
                    Text(localized("Активные", "Active", "Faol", "Фаол")).tag(IumrahTripsHistoryScope.active)
                    Text(localized("Прошлые", "Past", "Oldingi", "Олдинги")).tag(IumrahTripsHistoryScope.past)
                }
                .pickerStyle(.segmented)
                .onChange(of: scope) { _, _ in IumrahHaptics.selection() }

                if filteredSessions.isEmpty {
                    emptyCard
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredSessions) { session in
                            NavigationLink {
                                BookingDetailView(bookingID: session.id)
                            } label: {
                                tripCard(session)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, IumrahFoundation.Space.section)
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .navigationTitle(localized("Мои поездки", "My trips", "Safarlarim", "Сафарларим"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    private var filteredSessions: [StoredBookingSession] {
        sessions.filter { session in
            let status = session.effectiveStatus.uppercased()
            switch scope {
            case .active:
                return !["COMPLETED", "CANCELLED"].contains(status)
            case .past:
                return ["COMPLETED", "CANCELLED"].contains(status)
            }
        }
        .sorted { lhs, rhs in
            if lhs.booking.input.startDate == rhs.booking.input.startDate {
                return lhs.booking.createdAt > rhs.booking.createdAt
            }
            return lhs.booking.input.startDate > rhs.booking.input.startDate
        }
    }

    private var emptyCard: some View {
        IumrahDiscoveryStatus(kind: .empty,
            title: scope == .active ? localized("Нет активных поездок", "No active trips", "Faol safar yo‘q", "Фаол сафар йўқ") : localized("История пока пуста", "No past trips yet", "Tarix hozircha bo‘sh", "Тарих ҳозирча бўш"),
            detail: scope == .active ? localized("Новая бронь появится здесь автоматически.", "A new booking will appear here automatically.", "Yangi bron shu yerda avtomatik paydo bo‘ladi.", "Янги брон шу ерда автоматик пайдо бўлади.") : localized("Завершённые и отменённые поездки будут храниться здесь.", "Completed and cancelled trips will stay here.", "Yakunlangan va bekor qilingan safarlar shu yerda saqlanadi.", "Якунланган ва бекор қилинган сафарлар шу ерда сақланади."),
            symbol: scope == .active ? "suitcase" : "clock.arrow.circlepath")
    }

    private func tripCard(_ session: StoredBookingSession) -> some View {
        IumrahStoredTripSummaryCard(session: session, language: settings.language)
    }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        }
    }
}
