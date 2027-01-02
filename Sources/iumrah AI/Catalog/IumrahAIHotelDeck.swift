#if IUMRAH_AI_PILOT
import SwiftUI

/// A deck belongs to one answer. Only its local view order changes. The
/// original hotel references and the text supplied by Kepler remain intact.
struct IumrahAIHotelDeck: View {
    let hotels: [IumrahAIHotel]
    let copy: IumrahAICopy
    let sort: String
    let sorted: (String, [Int]) -> Void

    @Environment(\.iumrahObserverNavigation) private var observer

    @ViewBuilder var body: some View {
        if !observer {
            if hotels.count == 1, let hotel = hotels.first {
                IumrahAIHotelCard(hotel: hotel)
            } else if hotels.count > 1 {
                AICatalogueResults(hotels: hotels, words: AICatalogueText(language: copy.language),
                                   sorted: sorted, order: AICatalogueOrder(rawValue: sort) ?? .source)
                    .id(hotels)
            }
        }
    }
}

private struct AICatalogueResults: View {
    let hotels: [IumrahAIHotel]
    let words: AICatalogueText

    let sorted: (String, [Int]) -> Void
    @State private var order: AICatalogueOrder

    init(hotels: [IumrahAIHotel], words: AICatalogueText,
         sorted: @escaping (String, [Int]) -> Void, order: AICatalogueOrder) {
        self.hotels = hotels
        self.words = words
        self.sorted = sorted
        self._order = State(initialValue: order)
    }
    @State private var comparing = false
    @State private var visibleID: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rows = order.apply(to: hotels, locale: words.locale)
        VStack(alignment: .leading, spacing: 8) {
            toolbar
            if comparing {
                AICatalogueTable(hotels: rows, words: words)
            } else if typeSize.isAccessibilitySize {
                // One readable vertical stack at accessibility sizes. Neither
                // the hotel names nor the review counts are line-limited.
                ForEach(rows) { hotel in IumrahAIHotelCard(hotel: hotel) }
            } else {
                ScrollView(.horizontal) {
                    // The protocol caps this list at three. Measuring the
                    // complete row keeps all covers and card bottoms aligned.
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(rows) { hotel in
                            IumrahAIHotelCard(hotel: hotel)
                                .containerRelativeFrame(.horizontal) { available, _ in
                                    min(356, max(1, available - 30))
                                }
                                .id(hotel.id)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollPosition(id: $visibleID, anchor: .leading)
                .accessibilityIdentifier("iumrah.ai.hotel.deck")
            }
        }
        .onChange(of: order) { _, value in
            let ordered = value.apply(to: hotels, locale: words.locale)
            visibleID = ordered.first?.id
            sorted(value.rawValue, ordered.compactMap { hotels.firstIndex(of: $0) })
        }
        .sensoryFeedback(.selection, trigger: order)
        .sensoryFeedback(.selection, trigger: comparing)
    }

    private var toolbar: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button {
                withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.press) { comparing.toggle() }
            } label: {
                Label(comparing ? words.cards : words.compare, systemImage: comparing ? "rectangle.stack" : "tablecells")
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("iumrah.ai.hotel.compare")

            let choices = AICatalogueOrder.choices(hotels)
            if choices.count > 1 {
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Menu {
                    Picker(words.sort, selection: $order) {
                        ForEach(choices, id: \.self) { option in
                            Text(words.order(option)).tag(option)
                        }
                    }
                } label: {
                    Label(order == .source ? words.sort : words.order(order), systemImage: "arrow.up.arrow.down")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(words.sort)
                .accessibilityValue(words.order(order))
                .accessibilityIdentifier("iumrah.ai.hotel.sort")
            }
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.semibold))
        .tint(.primary)
    }
}

private struct AICatalogueTable: View {
    let hotels: [IumrahAIHotel]
    let words: AICatalogueText
    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasScores: Bool { hotels.contains { $0.rating != nil } }
    private var hasCounts: Bool { hotels.contains { $0.reviewCount != nil } }
    private var hasStars: Bool { hotels.contains { $0.stars != nil } }
    private var city: String { L10n.city(hotels.first?.city ?? "", words.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: city)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if !hasScores && !hasCounts && !hasStars {
                Text(words.noMetrics)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                stacked
            } else if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    grid
                    stacked
                }
            }
            if hasScores {
                Text(words.scale)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(IumrahFoundation.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(
            cornerRadius: IumrahFoundation.Radius.smallCard, style: .continuous))
        .accessibilityIdentifier("iumrah.ai.hotel.table")
    }

    private var grid: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text(words.hotel).frame(minWidth: 104, alignment: .leading)
                if hasScores { Text(words.rating).gridColumnAlignment(.trailing) }
                if hasCounts { Text(words.reviews).gridColumnAlignment(.trailing) }
            }
            .fixedSize(horizontal: true, vertical: false)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
            ForEach(hotels) { hotel in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    open(hotel, showStars: true)
                        .frame(minWidth: 104, idealWidth: 130, maxWidth: .infinity, alignment: .leading)
                    if hasScores { cell(words.score(hotel), title: words.rating) }
                    if hasCounts { cell(hotel.reviewCount.map(words.count), title: words.reviews) }
                }
            }
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(hotels) { hotel in
                Divider()
                open(hotel, showStars: false)
                if hasStars { LabeledContent(words.stars, value: hotel.stars.map(words.count) ?? words.missing) }
                if hasScores { LabeledContent(words.rating, value: words.score(hotel) ?? words.missing) }
                if hasCounts { LabeledContent(words.reviews, value: hotel.reviewCount.map(words.count) ?? words.missing) }
            }
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func cell(_ value: String?, title: String) -> some View {
        Text(verbatim: value ?? "—")
            .font(.subheadline.monospacedDigit())
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(title)
            .accessibilityValue(value ?? words.missing)
    }

    private func open(_ hotel: IumrahAIHotel, showStars: Bool) -> some View {
        NavigationLink {
            IumrahAIHotelDestination(hotel: hotel)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: hotel.name)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                if showStars, hasStars {
                    Text(verbatim: hotel.stars.map { String(repeating: "★", count: $0) } ?? "—")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(words.stars)
                        .accessibilityValue(hotel.stars.map(words.count) ?? words.missing)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("iumrahAI.hotel." + hotel.id)
    }
}
#endif
