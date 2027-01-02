#if IUMRAH_AI_PILOT
import SwiftUI

@MainActor
struct AITripReview: View {
    let panel: AITripPanel
    @ObservedObject var store: IumrahAIStore
    let copy: IumrahAICopy
    let online: Bool
    let submit: (AIJourneyQuery) -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var checkout: AIBookingIntent05?
    @State private var editingContext: String?
    @State private var editing: AIJourneyEditor?
    @State private var path: [String] = []
    @State private var closeAfterEdit = false

    private var answer: AIAnswer? {
        guard store.paired, store.dialog.id == panel.chat else { return nil }
        return store.dialog.turns.first { $0.id == panel.turn && $0.variantIndex == panel.variant && $0.complete }
    }
    private var current: Bool {
        store.dialog.turns.last(where: { $0.complete && $0.journey != nil })?.id == panel.turn
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let answer, let journey = answer.journey, journey.rich != nil {
                    if let id = panel.offer {
                        details(answer, journey, id)
                    } else {
                        AITripComparison(result: journey, copy: copy, choice: answer.choice,
                                         show: { id in path.append(id) }, earlier: !current,
                                         edit: {
                            guard current, online, store.choosing == nil else { return }
                            editingContext = journey.context
                            editing = AIJourneyEditor(journey.fields)
                        }, canEdit: online && store.choosing == nil)
                            .navigationDestination(for: String.self) { id in
                                details(answer, journey, id)
                            }
                    }
                } else {
                    Text(copy.tripOld).onAppear { dismiss() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.doneLabel) { dismiss() }.accessibilityIdentifier("iumrah.ai.rich.close")
                }
            }
        }
        .sheet(item: $checkout, onDismiss: {
            if closeAfterEdit { dismiss() }
        }) { intent in
            AIBookingReview05(intent: intent, store: store, copy: copy, online: online) {
                closeAfterEdit = true
            }
        }
        .sheet(item: $editing, onDismiss: {
            if closeAfterEdit { dismiss() }
        }) { editor in
            AIJourneySheet(editor: editor, copy: copy, available: online, notice: store.notice) { query in
                guard editingContext == store.dialog.activeJourney?.context, submit(query) else { return false }
                closeAfterEdit = true
                return true
            }
        }
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(store.choosing != nil)
        .tint(.primary)
        .opacity(phase == .active && store.paired ? 1 : 0)
        .privacySensitive()
    }

    @ViewBuilder private func details(_ answer: AIAnswer, _ journey: AIJourneyResult, _ id: String) -> some View {
        if let row = AITripOption.list(journey).first(where: { $0.id == id }) {
            let error = store.choiceError
            AITripDetail(result: journey, row: row, copy: copy, choice: answer.choice,
                         current: current, online: online, saving: store.choosing != nil,
                         failure: error?.id == answer.choice?.requestID ? error?.code : nil,
                         edit: {
                let latest = store.dialog.activeJourney
                editingContext = latest?.context
                editing = AIJourneyEditor(latest?.fields)
            },
                         save: {
                guard online, phase == .active, current else { return }
                store.choose(id, turnID: panel.turn, in: panel.chat)
            }, checkout: {
                guard online, phase == .active, current, let choice = answer.choice, choice.offerID == id else { return }
                checkout = AIBookingIntent05(chat: panel.chat, turn: panel.turn, variant: panel.variant,
                    journey: journey, choice: choice, locale: copy.language.rawValue)
            }, bookedID: answer.bookingID)
        }
    }
}

struct AITripComparison: View {
    let result: AIJourneyResult
    let copy: IumrahAICopy
    let choice: AIChoice?
    let show: (String) -> Void
    var earlier = false
    var edit: (() -> Void)? = nil
    var canEdit = true

    @State private var order: AITripOption.Sort = .price
    @State private var perPerson = false
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase

    private func sortTitle(_ sort: AITripOption.Sort) -> String {
        switch sort {
        case .price: return copy.tripPrice
        case .time: return copy.tripFaster
        case .stars: return copy.tripStars
        }
    }

    private func number(_ row: AITripOption) -> String {
        let n = (result.offers.firstIndex { $0.id == row.id } ?? 0) + 1
        return copy.tripOption + " " + String(n)
    }
    private func amount(_ row: AITripOption) -> Int {
        perPerson ? row.offer.perPersonCents : row.offer.totalCents
    }

    var body: some View {
        let rows = AITripOption.list(result, sort: order)
        let now = Date()
        let expiry = Date(timeIntervalSince1970: Double(result.cutoff ?? 0))
        TimelineView(.explicit(expiry > now ? [now, expiry] : [now])) { time in
            let expired = result.expired(at: max(time.date, Date()))
            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        tools
                        if earlier {
                            Label(copy.tripOld, systemImage: "clock.arrow.circlepath").font(.headline)
                        } else if expired {
                            Label(copy.expiredPrice, systemImage: "clock.badge.exclamationmark").font(.headline)
                        }
                        if let first = rows.first {
                            common(first)
                            if size.isAccessibilitySize || proxy.size.width < CGFloat(164 * rows.count + 32) {
                                ForEach(rows) { row in vertical(row, rows, expired || earlier) }
                            } else {
                                table(rows, expired || earlier)
                            }
                        }
                        Text((result.source == .pilot ? "Kepler · " + copy.testData : "Kepler") +
                             " · " + copy.priceThrough + " " + copy.priceTime(expiry))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 20)
                    .animation(reduce ? nil : .easeInOut(duration: 0.22), value: order)
                }
            }
        }
        .allowsHitTesting(phase == .active)
        .background(Color.iumrahPageBackground)
        .navigationTitle(copy.tripCompare)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: order)
        .sensoryFeedback(.selection, trigger: perPerson)
        .accessibilityIdentifier("iumrah.ai.rich.table")
    }

    private var units: some View {
        Picker(copy.groupEstimate, selection: $perPerson) {
            Text(copy.scopeGroup).tag(false)
            Text(copy.scopePerson).tag(true)
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if size.isAccessibilitySize {
                    units.pickerStyle(.menu).frame(minHeight: 44)
                } else {
                    units.pickerStyle(.segmented)
                }
            }.accessibilityIdentifier("iumrah.ai.rich.unit")
            if let edit, !earlier {
                Button(action: edit) {
                    Label(copy.editJourney, systemImage: "calendar").frame(minHeight: 44)
                }
                .disabled(!canEdit)
                .accessibilityIdentifier("iumrah.ai.rich.compare.edit")
            }
            Menu {
                Picker(copy.tripSort, selection: $order) {
                    ForEach(AITripOption.Sort.allCases, id: \.self) { sort in
                        Text(sortTitle(sort)).tag(sort)
                    }
                }
            } label: {
                Label(sortTitle(order), systemImage: "arrow.up.arrow.down")
                    .font(.callout.weight(.semibold)).frame(minHeight: 44)
            }.accessibilityIdentifier("iumrah.ai.rich.sort")
        }
    }

    private func common(_ row: AITripOption) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(copy.journeyRoute(row.offer.route)).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(copy.dateLabel(row.offer.start) + " – " + copy.dateLabel(row.offer.end))
            Text(copy.party + " " + String(row.offer.adults + row.offer.children + row.offer.infants) +
                 " · " + copy.rooms + " " + String(row.offer.rooms))
                .foregroundStyle(.secondary)
        }.font(.subheadline)
    }

    private func price(_ row: AITripOption, _ rows: [AITripOption], _ expired: Bool) -> some View {
        let difference = amount(row) - (rows.map(amount).min() ?? amount(row))
        return VStack(alignment: .leading, spacing: 5) {
            Text(copy.amountLabel(amount(row))).font(.title2.bold()).monospacedDigit()
                .strikethrough(expired).contentTransition(.numericText())
            if !expired {
                Text(difference == 0 ? copy.tripMinimum : "+" + copy.amountLabel(difference))
                    .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .accessibilityLabel(difference == 0 ? copy.tripMinimum : copy.tripDifference + " " + copy.amountLabel(difference))
            }
        }.accessibilityElement(children: .combine)
    }

    private func values(_ row: AITripOption) -> [String] {
        let o = row.offer
        var values = [o.outbound + " · " + o.inbound, copy.flightLength(row.data.flightSeconds),
                      o.stops == 0 ? copy.tripDirect : copy.stops + " " + String(o.stops)]
        values += row.data.stays.map { row.hotel($0) + " · " + String($0.stars) + "★" }
        return values
    }
    private var titles: [String] {
        [copy.tripFlights, copy.tripFlightTime, copy.stops, copy.makkahName] +
            (result.offers.first?.medinaHotel == nil ? [] : [copy.madinahName])
    }

    private func link(_ row: AITripOption) -> some View {
        Button { show(row.id) } label: {
            Text(choice?.receipt?.offerId == row.id ? copy.tripSaved : copy.tripDetails)
                .font(.callout.weight(.semibold)).multilineTextAlignment(.center)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color.iumrahRaisedBackground, in: Capsule())
        }.buttonStyle(.plain)
        .accessibilityLabel(number(row) + " · " + copy.tripDetails)
        .accessibilityIdentifier("iumrah.ai.rich.open." + row.id)
    }

    private func columns<Content: View>(_ rows: [AITripOption], @ViewBuilder cell: @escaping (AITripOption) -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(rows) { row in
                cell(row).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func table(_ rows: [AITripOption], _ expired: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            columns(rows) { row in
                VStack(alignment: .leading, spacing: 6) {
                    Text(number(row)).font(.headline)
                    price(row, rows, expired)
                }
            }
            ForEach(titles.indices, id: \.self) { index in
                Divider()
                Text(titles[index]).foregroundStyle(.secondary).font(.subheadline)
                columns(rows) { row in
                    let label = values(row)[index]
                    Text(verbatim: label).font(.body.weight(.medium))
                        .accessibilityLabel(number(row) + " · " + titles[index] + " · " + label)
                }
            }
            columns(rows) { row in link(row) }
        }
    }

    private func vertical(_ row: AITripOption, _ rows: [AITripOption], _ expired: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(number(row)).font(.headline).accessibilityAddTraits(.isHeader)
            price(row, rows, expired)
            ForEach(titles.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 3) {
                    Text(titles[index]).font(.footnote).foregroundStyle(.secondary)
                    Text(verbatim: values(row)[index])
                }.accessibilityElement(children: .combine)
            }
            link(row)
        }
    }
}
#endif
