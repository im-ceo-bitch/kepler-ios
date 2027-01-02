#if IUMRAH_AI_PILOT
import SwiftUI

extension IumrahAICopy {
    func tripDate(_ seconds: Int, airport: String, clock: Bool) -> String {
        let local = TimeZone(secondsFromGMT: (["JED", "MED"].contains(airport) ? 3 : 5) * 3600)!
        let style = Date.FormatStyle(date: clock ? .omitted : .abbreviated, time: clock ? .shortened : .omitted,
            locale: Locale(identifier: language.localeIdentifier), calendar: Calendar(identifier: .gregorian), timeZone: local)
        return Date(timeIntervalSince1970: Double(seconds)).formatted(style)
    }

    func flightLength(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let duration = Duration.seconds(minutes * 60)
        return duration.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)
            .locale(Locale(identifier: language.localeIdentifier)))
    }

    func tripPriceLabel(_ kind: String) -> String {
        switch kind {
        case "flight_roundtrip", "flight_outbound": return tripFlights
        case "makkah_hotel": return hotels + " · " + makkahName
        case "madinah_hotel": return hotels + " · " + madinahName
        case "visa": return tripVisa
        case "meals": return tripFood
        case "transfers": return tripTransfer
        case "vip_transfer_upgrade": return tripTransfer + " · VIP"
        case "haramain_train_addon": return train
        case "accompaniment": return tripGuide
        case "ziyarat_makkah": return tripVisits + " · " + makkahName
        case "ziyarat_madinah": return tripVisits + " · " + madinahName
        case "support": return tripSupport
        case "payment": return tripFee
        default: return tripRounding
        }
    }

    func tripSummary(_ item: AITripOption, _ result: AIJourneyResult, selected: Bool = false) -> String {
        let o = item.offer
        let source = result.source == .pilot ? "Kepler · " + testData : "Kepler"
        var lines = ["iumrah · " + journeyRoute(o.route), source, dateLabel(o.start) + " – " + dateLabel(o.end),
                     party + " " + String(o.adults + o.children + o.infants) + " · " + rooms + " " + String(o.rooms),
                     o.origin + " → " + o.destination + " · " + o.outbound]
        for stay in item.orderedStays {
            let city = stay.city == "Makkah" ? makkahName : madinahName
            let pair = item.dates(stay)
            lines.append(city + " · " + item.hotel(stay) + " · " + dateLabel(pair.0) + " – " + dateLabel(pair.1))
        }
        if result.fields?.train == true { lines.append(train) }
        lines.append(o.returnOrigin + " → " + o.origin + " · " + o.inbound)
        lines.append(groupEstimate + " · " + amountLabel(o.totalCents))
        lines.append(perPerson + " · " + amountLabel(o.perPersonCents))
        lines.append(priceThrough + " " + priceTime(Date(timeIntervalSince1970: Double(result.cutoff ?? o.expiresAt))))
        lines.append(selected ? selectionOnly : tripNotBooked)
        return lines.joined(separator: "\n")
    }
}

struct AITripPanel: Identifiable {
    let id = UUID()
    let chat: String
    let turn: String
    let variant: Int
    let offer: String?
}

struct AITripDeck: View {
    let result: AIJourneyResult
    let choice: AIChoice?
    let copy: IumrahAICopy
    let enabled: Bool
    let open: (String?) -> Void
    let edit: () -> Void
    var earlier = false

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @State private var focus: String?
    @State private var sources = false

    var body: some View {
        let rows = AITripOption.list(result)
        let now = Date()
        let end = Date(timeIntervalSince1970: Double(result.cutoff ?? 0))
        TimelineView(.explicit(end > now ? [now, end] : [now])) { time in
            let expired = result.expired(at: max(Date(), time.date))
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(copy.tripOptions).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 6)
                    if rows.count > 1 && !size.isAccessibilitySize {
                        let index = rows.firstIndex { $0.id == focus } ?? 0
                        Text("\(index + 1) / \(rows.count)").font(.footnote.weight(.medium))
                            .monospacedDigit().foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
                if result.status == .overBudget {
                    Label(copy.outsideBudget, systemImage: "exclamationmark.circle").font(.subheadline.bold())
                }
                if expired { Label(copy.expiredPrice, systemImage: "clock.badge.exclamationmark").font(.headline) }
                if size.isAccessibilitySize || rows.count == 1 {
                    ForEach(rows) { row in card(row, expired: expired || earlier, stacked: true) }
                } else {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(rows) { row in
                                card(row, expired: expired || earlier, stacked: false)
                                    .containerRelativeFrame(.horizontal) { width, _ in min(max(width - 26, 1), 390) }
                                    .id(row.id)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $focus)
                    .scrollIndicators(.hidden)
                    .accessibilityIdentifier("iumrah.ai.rich.deck")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { commands(rows.count, expired) }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { commands(rows.count, expired) }
                }
                DisclosureGroup(isExpanded: $sources) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(copy.updated + " · " + copy.priceTime(Date(timeIntervalSince1970: Double(result.observedAt))))
                        Text(copy.priceThrough + " · " + copy.priceTime(end))
                        Text(copy.noBooking)
                    }.font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label(result.source == .pilot ? "Kepler · " + copy.testData : "Kepler", systemImage: "clock")
                        .font(.subheadline).frame(minHeight: 44)
                }.foregroundStyle(.secondary).tint(.secondary)
                .accessibilityIdentifier("iumrah.ai.rich.source")
            }
            .accessibilityIdentifier("iumrah.ai.plan.result." + result.status.rawValue)
        }
        .allowsHitTesting(phase == .active)
    }

    @ViewBuilder private func commands(_ count: Int, _ expired: Bool) -> some View {
        if count > 1 {
            Button { open(nil) } label: {
                Label(copy.tripCompare, systemImage: "rectangle.split.2x1").font(.callout.weight(.semibold))
                    .padding(.horizontal, 16).frame(minHeight: 48)
                    .foregroundStyle(Color.iumrahPageBackground).background(Color.primary, in: Capsule())
            }.buttonStyle(.plain).accessibilityIdentifier("iumrah.ai.rich.compare")
        }
        if !earlier {
            Button(action: edit) {
                Label(expired ? copy.recheck : copy.editJourney, systemImage: expired ? "arrow.clockwise" : "slider.horizontal.3")
                    .font(.callout.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 48)
            }
            .buttonStyle(.plain).disabled(!enabled).accessibilityIdentifier("iumrah.ai.plan.edit")
        }
    }

    private func card(_ row: AITripOption, expired: Bool, stacked: Bool) -> some View {
        let o = row.offer
        let selected = choice?.receipt?.offerId == o.id
        let index = (result.offers.firstIndex(where: { $0.id == o.id }) ?? 0) + 1
        return Button { open(o.id) } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(copy.tripOption + " " + String(index)).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Image(systemName: selected ? "checkmark.circle.fill" : "arrow.up.forward")
                        .font(.callout.weight(.medium)).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(copy.journeyRoute(o.route)).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                    Text(copy.dateLabel(o.start) + " – " + copy.dateLabel(o.end))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Label {
                        Text(verbatim: "\u{2066}" + o.origin + " → " + o.destination + "\u{2069} · " +
                             (o.stops == 0 ? copy.tripDirect : copy.stops + " " + String(o.stops)))
                    } icon: { Image(systemName: "airplane") }
                    ForEach(row.orderedStays) { stay in
                        Label {
                            Text(verbatim: row.hotel(stay) + " · " + String(stay.stars) + "★")
                                .lineLimit(stacked ? nil : 2)
                        } icon: { Image(systemName: "bed.double") }
                    }
                }.font(.subheadline).labelStyle(.titleAndIcon)
                if !stacked { Spacer(minLength: 0) }
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy.scopeGroup + " · " + String(o.adults + o.children + o.infants))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(copy.amountLabel(o.totalCents)).font(.title.bold()).monospacedDigit().strikethrough(expired)
                    Text(copy.perPerson + " · " + copy.amountLabel(o.perPersonCents))
                        .font(.subheadline).foregroundStyle(.secondary).strikethrough(expired)
                }
                if selected {
                    Label(copy.tripSaved, systemImage: "checkmark.circle.fill").font(.callout.weight(.semibold))
                } else {
                    Label(choice?.offerID == o.id ? copy.tripUnknown : copy.tripDetails, systemImage: "chevron.forward")
                        .font(.callout.weight(.semibold))
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: stacked ? nil : .infinity, alignment: .topLeading)
            .padding(20)
            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.primary.opacity(selected ? 0.6 : 0.09), lineWidth: selected ? 1.5 : 0.75))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }.buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("iumrah.ai.plan.offer." + row.id)
    }
}
#endif
