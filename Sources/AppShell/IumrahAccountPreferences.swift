import SwiftUI

struct IumrahAccountPreferences: View {
    let isSignedIn: Bool
    @EnvironmentObject private var settings: AppSettingsStore
    @AppStorage("iumrah.autoPageHelp") private var automaticPageHelp = true
    @State private var languagePresented = false
    private var language: AppSettingsStore.Language { settings.language }

    var body: some View {
        IumrahAccountGroup(title: IumrahServiceLabels.text(language, "Настройки", "Settings", "Sozlamalar", "Созламалар")) {
            Button {
                IumrahHaptics.soft()
                languagePresented = true
            } label: {
                IumrahAccountRow(symbol: "globe",
                    title: IumrahServiceLabels.text(language, "Язык", "Language", "Til", "Тил"),
                    detail: language.title)
            }
            .buttonStyle(.plain)
            IumrahAccountDivider()
            NavigationLink { IumrahAppearanceView() } label: {
                IumrahAccountRow(symbol: "circle.lefthalf.filled", title: IumrahNavigationCopy.appearance(language),
                                 detail: settings.appearance.title(language))
            }
            .buttonStyle(.plain)
            IumrahAccountDivider()
            NavigationLink { AccountNotificationsView() } label: {
                IumrahAccountRow(symbol: "bell", title: IumrahNavigationCopy.notifications(language))
            }
            .buttonStyle(.plain)
            if isSignedIn {
                IumrahAccountDivider()
                NavigationLink { IumrahAccountSecurityView() } label: {
                    IumrahAccountRow(symbol: "lock.shield",
                        title: IumrahServiceLabels.text(language, "Безопасность", "Security", "Xavfsizlik", "Хавфсизлик"))
                }
                .buttonStyle(.plain)
            }
            IumrahAccountDivider()
            Toggle(isOn: $automaticPageHelp) {
                IumrahAccountRow(symbol: "questionmark.circle", title: IumrahNavigationCopy.text(language,
                    "Подсказки", "Tips", "Maslahatlar", "Маслаҳатлар", "تلميحات", "İpuçları", "Kiat", "Petua"), navigates: false)
            }
            .toggleStyle(.switch).tint(.green)
            if isSignedIn { IumrahPersonalizationSettings() }
        }
        .fullScreenCover(isPresented: $languagePresented) {
            NavigationStack { IumrahLanguageSelectionSheet(currentLanguage: language) }
        }
    }
}

private struct IumrahPersonalizationSettings: View {
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @State private var confirming = false
    private var language: AppSettingsStore.Language { settings.language }

    var body: some View {
        IumrahAccountDivider()
        Toggle(isOn: Binding(get: { history.enabled }, set: { history.setEnabled($0) })) {
            IumrahAccountRow(symbol: "slider.horizontal.3", title: IumrahNavigationCopy.text(language,
                "Персональные рекомендации", "Personal recommendations", "Shaxsiy tavsiyalar", "Шахсий тавсиялар",
                "توصيات مخصصة", "Kişisel öneriler", "Rekomendasi pribadi", "Cadangan peribadi"), navigates: false)
        }
        .toggleStyle(.switch).tint(.green)
        IumrahAccountDivider()
        Button { confirming = true } label: {
            IumrahAccountRow(symbol: "clock.arrow.circlepath", title: IumrahNavigationCopy.text(language,
                "Очистить недавние действия", "Clear recent activity", "So‘nggi tarixni tozalash", "Сўнгги тарихни тозалаш",
                "مسح النشاط الأخير", "Son etkinliği temizle", "Hapus aktivitas terbaru", "Kosongkan aktiviti terkini"), navigates: false)
        }
        .buttonStyle(.plain)
        .confirmationDialog(IumrahServiceLabels.text(language, "Очистить недавние действия?", "Clear recent activity?",
                "So‘nggi harakatlar tozalansinmi?", "Сўнгги ҳаракатлар тозалансинми?"),
                            isPresented: $confirming, titleVisibility: .visible) {
            Button(IumrahServiceLabels.text(language, "Очистить историю", "Clear activity", "Tozalash", "Тозалаш"),
                   role: .destructive) {
                history.clear(owner: HomePersonalizationStore.owner(account))
            }
        }
    }
}

struct IumrahAccountInformation: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    private var language: AppSettingsStore.Language { settings.language }

    var body: some View {
        IumrahAccountGroup(title: IumrahServiceLabels.text(language, "Помощь и информация", "Help and information",
                                                           "Yordam va ma’lumot", "Ёрдам ва маълумот")) {
            if account.isAuthenticated {
                NavigationLink {
                    IumrahTelegramIntegrationView(preferredBookingID: bookings.preferredServiceTripID(for: account.bearerToken))
                } label: {
                    IumrahAccountRow(symbol: "paperplane", title: IumrahNavigationCopy.text(language,
                        "Подключение Telegram", "Connect Telegram", "Telegramni ulash", "Telegram’ни улаш",
                        "ربط تيليجرام", "Telegram bağla", "Hubungkan Telegram", "Sambungkan Telegram"))
                }
                .buttonStyle(.plain)
                IumrahAccountDivider()
            }
            policy(.paymentSecurity, symbol: "creditcard", title: IumrahNavigationCopy.text(language, "Оплата", "Payment",
                "To‘lov", "Тўлов", "الدفع", "Ödeme", "Pembayaran", "Pembayaran"))
            IumrahAccountDivider()
            policy(.refund, symbol: "arrow.uturn.backward", title: IumrahNavigationCopy.text(language, "Возвраты", "Refunds",
                "Qaytarish", "Қайтариш", "المبالغ المستردة", "İadeler", "Pengembalian dana", "Bayaran balik"))
            IumrahAccountDivider()
            policy(.privacy, symbol: "hand.raised", title: IumrahNavigationCopy.text(language, "Конфиденциальность", "Privacy",
                "Maxfiylik", "Махфийлик", "الخصوصية", "Gizlilik", "Privasi", "Privasi"))
            IumrahAccountDivider()
            NavigationLink { WhyIumrahView() } label: {
                IumrahAccountRow(symbol: "info.circle", title: IumrahServiceLabels.text(language, "О приложении", "About iumrah",
                    "Ilova haqida", "Илова ҳақида"))
            }
            .buttonStyle(.plain)
        }
    }

    private func policy(_ kind: IumrahPolicyKind, symbol: String, title: String) -> some View {
        NavigationLink { IumrahPolicyDetailView(kind: kind) } label: { IumrahAccountRow(symbol: symbol, title: title) }
            .buttonStyle(.plain)
    }
}

extension BookingStore {
    /// Resolve when opening a service. Never reuse another owner’s preferred trip.
    func preferredServiceTripID(for token: String?) -> String? {
        let active = journeySessions(accountToken: token).filter {
            guard let phase = $0.journeyCandidate.status.phase else { return false }
            return phase != .completed && phase != .discovery
        }
        if let selected = journeySnapshot(accountToken: token)?.operationalBookingID,
           active.contains(where: { $0.id == selected }) { return selected }
        let order: [IumrahJourneyPhase] = [.travel, .ready, .preparation, .payment, .verification]
        return active.min {
            let lhs = order.firstIndex(of: $0.journeyCandidate.status.phase ?? .discovery) ?? order.count
            let rhs = order.firstIndex(of: $1.journeyCandidate.status.phase ?? .discovery) ?? order.count
            return lhs == rhs ? $0.booking.input.startDate < $1.booking.input.startDate : lhs < rhs
        }?.id
    }
}
