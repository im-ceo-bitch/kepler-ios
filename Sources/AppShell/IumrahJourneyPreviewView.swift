import SwiftUI

/// Preview uses only the pure page catalogue and a local tab selection. No
/// operational destination, user payload or network request is reachable.
struct IumrahJourneyPreviewView: View {
    let phase: IumrahJourneyPhase
    let openMenu: (() -> Void)?
    let returnToActual: () -> Void
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            ForEach(IumrahAdaptivePages.previewTabs(phase), id: \.self) { item in
                if let page = IumrahAdaptivePages.definition(phase, item) {
                    IumrahPreviewPage(page: page, openMenu: openMenu, returnToActual: returnToActual, selectTab: { next in tab = next })
                        .tabItem { Label(IumrahAdaptivePages.previewTitle(item, phase: phase), systemImage: IumrahAdaptivePages.previewSymbol(item, phase: phase)) }
                        .tag(item)
                }
            }
        }
        .tint(.primary)
        .accessibilityIdentifier("iumrah.preview.\(phase.rawValue)")
    }
}

private struct IumrahPreviewPage: View {
    let page: IumrahPageDefinition
    let openMenu: (() -> Void)?
    let returnToActual: () -> Void
    let selectTab: (AppTab) -> Void
    @State private var selectedCard: IumrahPageCard?
    @State private var moment: IumrahTripMoment = .makkah
    private var cards: [IumrahPageCard] {
        var context = IumrahCardContext()
        if page.phase == .travel { context.stage = moment; context.hasNextEvent = true }
        return IumrahAdaptivePages.cards(for: page, context: context)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IumrahDesign.pagePadding) {
                header
                VStack(alignment: .leading, spacing: 18) {
                    if page.phase == .travel && page.tab == .home {
                        Picker("Этап маршрута", selection: $moment) {
                            ForEach(IumrahTripMoment.allCases, id: \.self) { value in Text(momentTitle(value)).tag(value) }
                        }.pickerStyle(.menu)
                    }
                    Text(page.tab == .home ? "Актуально для вас" : IumrahAdaptivePages.previewTitle(page.tab, phase: page.phase))
                        .font(.system(.title2, design: .default, weight: .bold))
                    IumrahAdaptiveCardShelf(cards: cards, detail: { $0.subtitle }, isEnabled: { _ in true }, open: { open($0) })
                    Text("Ознакомительный режим. Реальные данные, документы и оплата не изменяются.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Вернуться к текущему состоянию", action: returnToActual).buttonStyle(IumrahPrimaryButtonStyle())
                }.padding(.horizontal, IumrahDesign.pagePadding).padding(.bottom, 24)
            }
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .sheet(item: $selectedCard) { card in
            if card.action == .airport {
                NavigationStack { IumrahAirportBoardScreen(demo: true).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Закрыть") { selectedCard = nil } } } }
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Демонстрационный режим").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Image(systemName: card.action.symbol).font(.largeTitle)
                    Text(card.title).font(.system(.largeTitle, design: .default, weight: .bold))
                    Text(card.subtitle)
                    Text("Данные и действия доступны только в соответствующей реальной поездке. В предпросмотре операции не выполняются.").font(.footnote).foregroundStyle(.secondary)
                    Button("Закрыть") { selectedCard = nil }.buttonStyle(IumrahPrimaryButtonStyle())
                }.padding(24)
            }.presentationDetents([.medium, .large])
            }
        }
        .accessibilityIdentifier("iumrah.preview.page.\(page.phase.rawValue).\(page.tab.rawValue)")
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            IumrahTabNavigationRow {
                if let openMenu {
                    IumrahHeaderButton(systemName: "line.3.horizontal", accessibilityLabel: "Меню", action: openMenu)
                }
            } trailing: {
                IumrahHeaderButton(systemName: "info.circle", accessibilityLabel: "О демонстрационном режиме") {
                    selectedCard = IumrahPageCard(.status, "Демонстрационный режим", "Вы знакомитесь с интерфейсом. Реальное состояние не изменяется.", .live)
                }
            }
            Text("Демонстрационный режим · \(page.phase.title)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.iumrahMuted)
                .padding(.horizontal, IumrahDesign.pagePadding)
            IumrahHeaderPills(labels: page.quick.map(\.title), symbols: page.quick.map(\.symbol), onSelect: openShortcut)
        }
        .padding(.top, 10)
    }

    private func openShortcut(_ index: Int) {
        guard page.quick.indices.contains(index),
              let card = cards.first(where: { $0.action == page.quick[index] }) else { return }
        open(card)
    }
    private func open(_ card: IumrahPageCard) {
        if let next = IumrahAdaptivePages.targetTab(for: card.action, phase: page.phase, from: page.tab, preview: true) { selectTab(next) }
        else { selectedCard = card }
    }
    private func momentTitle(_ value: IumrahTripMoment) -> String {
        switch value {
        case .departure: return "День вылета"
        case .arrival: return "Прибытие"
        case .checkIn: return "Заселение"
        case .umrah: return "Совершение умры"
        case .makkah: return "Мекка"
        case .transfer: return "Переезд"
        case .madinah: return "Медина"
        case .returning: return "Возвращение"
        }
    }
}
