#if IUMRAH_AI_PILOT
import SwiftUI

struct IumrahAIHotelCard: View {
    let hotel: IumrahAIHotel
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let words = AICatalogueText(language: settings.language)
        let city = L10n.city(hotel.city, settings.language)
        if !observer {
            NavigationLink {
                IumrahAIHotelDestination(hotel: hotel)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    AIStayImage(path: hotel.coverPath)
                        .frame(height: typeSize.isAccessibilitySize ? 108 : 156)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: hotel.name)
                                .font(.headline)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { locality(city) }.fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 4) { locality(city) }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                        if let amount = hotel.reviewCount {
                            Spacer(minLength: 0)
                            reviewLine(words, amount: amount)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .padding(IumrahFoundation.Space.md)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .iumrahSurface(radius: IumrahFoundation.Radius.smallCard,
                               fill: .iumrahRaisedBackground, stroke: Color.primary.opacity(0.07))
                .contentShape(RoundedRectangle(cornerRadius: IumrahFoundation.Radius.smallCard, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: words.description(hotel, city: city)))
            .accessibilityIdentifier("iumrahAI.hotel." + hotel.id)
        }
    }

    @ViewBuilder private func locality(_ city: String) -> some View {
        Text(verbatim: city)
        if let stars = hotel.stars {
            Text(verbatim: String(repeating: "★", count: stars))
                .font(.caption2)
                .foregroundStyle(.primary)
        }
    }

    private func reviewLine(_ words: AICatalogueText, amount: Int) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            if let value = words.score(hotel) {
                Text(verbatim: value)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
            }
            Text(verbatim: words.reviews + " · " + words.count(amount))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Resolve the reference against the current iOS catalog on tap. A stale history
/// entry must never construct a HotelSummary or open a different property.
struct IumrahAIHotelDestination: View {
    let hotel: IumrahAIHotel
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @State private var phase: Phase = .loading
    @State private var attempt = 0

    private enum Phase {
        case loading, missing, failed
        case resolved(HotelSummary)
    }

    var body: some View {
        Group {
            if !observer {
                if case let .resolved(summary) = phase {
                    HotelDetailView(hotel: summary)
                        .accessibilityIdentifier("iumrah.ai.detail." + hotel.id)
                } else {
                    ScrollView {
                        status.padding(IumrahDesign.pagePadding)
                    }
                    .navigationTitle(hotel.name)
                    .iumrahInternalNavigation()
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task(id: observer ? -1 : attempt) {
            guard !observer else { phase = .missing; return }
            if case .resolved = phase { return }
            phase = .loading
            do {
                let rows = try await HotelCatalogService().listHotels(city: hotel.city)
                guard !Task.isCancelled else { return }
                let matches = rows.filter { $0.id == hotel.id }
                guard matches.count == 1, let current = matches.first,
                      current.city == hotel.city, current.status == "published",
                      current.name.trimmingCharacters(in: .whitespacesAndNewlines) == hotel.name else {
                    phase = .missing
                    return
                }
                phase = .resolved(current)
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .loading:
            IumrahDiscoveryStatus(kind: .loading, title: L10n.text("hotel_loading_detail", settings.language))
        case .missing:
            IumrahDiscoveryStatus(kind: .empty, title: IumrahNavigationCopy.text(settings.language,
                "Данные отеля изменились. Обновите поиск в чате.",
                "This listing has changed. Search again in the chat.",
                "Mehmonxona ma’lumotlari o‘zgardi. Chatda qayta qidiring.",
                "Меҳмонхона маълумотлари ўзгарди. Чатда қайта қидиринг.",
                "تغيّرت بيانات الفندق. أعد البحث في المحادثة.",
                "Otel bilgileri değişti. Sohbette yeniden arayın.",
                "Informasi hotel berubah. Cari lagi di obrolan.",
                "Maklumat hotel telah berubah. Cari semula dalam sembang."))
        case .failed:
            IumrahDiscoveryStatus(kind: .failed, title: L10n.text("hotels_load_error", settings.language),
                symbol: "wifi.exclamationmark", actionTitle: L10n.text("retry", settings.language),
                action: { attempt += 1 })
        case .resolved:
            EmptyView()
        }
    }
}
#endif
