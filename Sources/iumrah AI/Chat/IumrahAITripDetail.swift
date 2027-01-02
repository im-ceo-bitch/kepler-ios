#if IUMRAH_AI_PILOT
import SwiftUI

/// Each tap references one validated offer. No combinations of legs or rooms
/// are assembled on the client. Editing starts a separate Kepler calculation.
struct AITripDetail: View {
    let result: AIJourneyResult
    let row: AITripOption
    let copy: IumrahAICopy
    let choice: AIChoice?
    let current: Bool
    let online: Bool
    let saving: Bool
    let failure: String?
    let edit: () -> Void
    let save: () -> Void
    var checkout: (() -> Void)? = nil
    var bookedID: String? = nil

    @State private var confirmation = false
    @State private var expanded = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    private var item: AIJourneyOffer { row.offer }
    private var number: String { String((result.offers.firstIndex(where: { $0.id == row.id }) ?? 0) + 1) }
    private var selected: AIChoiceReceipt? { choice?.offerID == row.id ? choice?.receipt : nil }
    private var invalid: Bool { ["conflict","changed","expired"].contains(failure ?? "") }
    private var cutoff: Date { Date(timeIntervalSince1970: Double(result.cutoff ?? item.expiresAt)) }
    private var source: String { result.source == .pilot ? "Kepler · " + copy.testData : "Kepler" }

    var body: some View {
        let now = Date()
        TimelineView(.explicit(cutoff > now ? [now, cutoff] : [now])) { instant in
            let expired = result.expired(at: max(Date(), instant.date))
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    overview(expired: expired)
                    if let selected { receipt(selected) }
                    route
                    stays
                    AITripPrice(row: row, copy: copy, expired: expired || invalid || !current)
                    notes
                    if !expired && !invalid && current {
                        ShareLink(item: copy.tripSummary(row, result, selected: selected != nil)) {
                            Label(copy.tripShare, systemImage: "square.and.arrow.up")
                                .font(.headline).frame(minHeight: 48)
                        }.accessibilityIdentifier("iumrah.ai.rich.share")
                    }
                    if size.isAccessibilitySize { controls(expired) }
                }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !size.isAccessibilitySize {
                    controls(expired).padding(.horizontal, 18).padding(.vertical, 10)
                        .frame(maxWidth: .infinity).background(Color.iumrahPageBackground)
                }
            }
            .onChange(of: expired) { _, stale in if stale { confirmation = false } }
        }
        .allowsHitTesting(phase == .active)
        .background(Color.iumrahPageBackground)
        .navigationTitle(copy.tripOption + " " + number)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase) { _, value in
            if value != .active { confirmation = false }
        }
        .confirmationDialog(copy.tripConfirm, isPresented: $confirmation, titleVisibility: .visible) {
            Button(copy.tripSave) {
                if maySave && !result.expired(at: Date()) { save() }
            }
            Button(copy.cancelPlan, role: .cancel) {}
        } message: {
            Text(verbatim: confirmationText)
        }
        .sensoryFeedback(.success, trigger: selected?.receiptId) { old, new in old == nil && new != nil }
        .accessibilityIdentifier("iumrah.ai.rich.detail")
    }

    private var confirmationText: String {
        let before = copy.tripFirst + " · " + copy.tripNone
        let after = copy.tripNow + " · " + copy.tripOption + " " + number + " · " + copy.journeyRoute(item.route)
        let names = row.orderedStays.map { row.hotel($0) }.joined(separator: " · ")
        let price = copy.groupEstimate + " " + copy.amountLabel(item.totalCents) + " · " + copy.priceThrough + " " + copy.priceTime(cutoff)
        let dates = copy.dateLabel(item.start) + " – " + copy.dateLabel(item.end)
        return [source, before, after, dates, names, item.outbound + " · " + item.inbound, price, copy.tripOnly].joined(separator: "\n")
    }

    private var maySave: Bool {
        phase == .active && current && online && !saving && !invalid && selected == nil && (choice == nil || choice?.offerID == row.id)
    }

    private func controls(_ expired: Bool) -> some View {
        VStack(spacing: 6) {
            if saving {
                HStack { ProgressView(); Text(copy.tripCheck).font(.callout) }.frame(minHeight: 56)
            } else if let checkout, result.source == .pilot, selected != nil, current, !invalid {
                Button(bookedID != nil || expired ? copy.checkStatus : copy.startBooking, action: checkout)
                    .buttonStyle(IumrahPrimaryButtonStyle()).disabled(!online)
                    .accessibilityIdentifier("iumrah.ai.checkout.review")
                Button(expired ? copy.recheck : copy.editJourney, action: edit)
                    .font(.callout.weight(.semibold)).frame(minHeight: 44).disabled(!online)
            } else if !current {
                Text(copy.tripOld).font(.footnote)
            } else if expired || invalid || choice != nil && choice?.offerID != row.id {
                if invalid { Text(copy.tripUpdated).font(.footnote).accessibilityIdentifier("iumrah.ai.rich.changed") }
                else if !expired, choice?.receipt != nil { Text(copy.tripSaved).font(.footnote) }
                else if !expired { Text(copy.tripUnknown).font(.footnote) }
                Button(copy.recheck, action: edit).buttonStyle(IumrahPrimaryButtonStyle()).disabled(!online)
            } else if selected != nil {
                Button(copy.editJourney, action: edit).buttonStyle(IumrahPrimaryButtonStyle()).disabled(!online)
            } else {
                if choice != nil {
                    Text(failure == "limit" ? copy.error("limit") : copy.tripUnknown).font(.footnote)
                }
                Button(!online ? copy.noNetwork : choice == nil ? copy.tripSave : copy.retry) {
                    if choice == nil { confirmation = true }
                    else if maySave { save() }
                }.buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(!maySave).accessibilityIdentifier("iumrah.ai.rich.save")
                Button(copy.editJourney, action: edit).frame(minHeight: 44).disabled(!online)
                    .font(.callout.weight(.semibold)).accessibilityIdentifier("iumrah.ai.rich.edit")
            }
        }.frame(maxWidth: 620)
    }

    private func overview(expired: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(copy.journeyRoute(item.route)).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text(copy.dateLabel(item.start) + " – " + copy.dateLabel(item.end)).font(.headline)
            Text(copy.party + " " + String(item.adults + item.children + item.infants) +
                 " · " + copy.rooms + " " + String(item.rooms) + " · " + copy.nights + " " +
                 String(item.makkahNights + item.medinaNights)).font(.subheadline)
            Text(source).font(.footnote).foregroundStyle(.secondary)
            Divider().padding(.vertical, 4)
            Text(copy.groupEstimate).font(.subheadline).foregroundStyle(.secondary)
            Text(copy.amountLabel(item.totalCents)).font(.largeTitle.bold()).monospacedDigit().strikethrough(expired || invalid || !current)
            Text(copy.perPerson + " · " + copy.amountLabel(item.perPersonCents)).strikethrough(expired || invalid || !current)
            if !current {
                Label(copy.tripOld, systemImage: "clock.arrow.circlepath").font(.headline)
            } else if expired || invalid {
                Label(expired ? copy.expiredPrice : copy.tripUpdated, systemImage: "clock.badge.exclamationmark")
                    .font(.headline)
            } else {
                Text(copy.priceThrough + " " + copy.priceTime(cutoff)).font(.footnote).foregroundStyle(.secondary)
            }
            if result.status == .overBudget {
                Label(copy.outsideBudget, systemImage: "exclamationmark.circle").font(.headline)
            }
        }
    }

    private func receipt(_ record: AIChoiceReceipt) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(copy.tripSaved, systemImage: "checkmark.circle.fill").font(.headline)
                .accessibilityIdentifier("iumrah.ai.rich.saved")
            Text(bookedID.map { copy.sandboxTitle + " · " + $0 } ?? copy.selectionOnly).font(.subheadline)
            DisclosureGroup(copy.tripReceipt) {
                Text(verbatim: record.receiptId).font(.footnote.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.font(.footnote).frame(minHeight: 44)
        }
        .padding(18).background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var route: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(copy.routePlan).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            flight(row.data.legs[0], from: item.origin, to: item.destination, number: item.outbound, title: copy.outward)
            ForEach(row.orderedStays) { stay in
                let makkah = stay.city == "Makkah"
                let n = makkah ? item.makkahNights : item.medinaNights
                let days = row.dates(stay)
                VStack(alignment: .leading, spacing: 4) {
                    Label((makkah ? copy.makkahName : copy.madinahName) + " · " + copy.nights + " " + String(n),
                          systemImage: "bed.double")
                        .font(.headline)
                    Text(copy.dateLabel(days.0) + " – " + copy.dateLabel(days.1)).font(.subheadline)
                        .foregroundStyle(.secondary)
                }.accessibilityElement(children: .combine)
                if result.fields?.train == true && stay.id == row.orderedStays.first?.id {
                    Label(copy.train, systemImage: "tram").font(.callout)
                }
            }
            flight(row.data.legs[1], from: item.returnOrigin, to: item.origin, number: item.inbound, title: copy.homeward)
            Text(copy.tripLocalTime).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func flight(_ leg: AIRichTrip.Leg, from: String, to: String, number: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: [title, leg.carrier, number].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(.medium))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    airport(from, leg.dep)
                    RouteStroke()
                    airport(to, leg.arr)
                }
                VStack(alignment: .leading, spacing: 8) {
                    airport(from, leg.dep)
                    Image(systemName: "arrow.down").foregroundStyle(.secondary)
                    airport(to, leg.arr)
                }
            }
            let count = leg.stops == 0 ? copy.tripDirect : copy.stops + " " + String(leg.stops)
            Text(copy.flightLength(leg.arr - leg.dep) + " · " + count)
                .font(.subheadline).foregroundStyle(.secondary)
            if let baggage = leg.baggage {
                Label(baggage, systemImage: "suitcase").font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18).background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("iumrah.ai.rich.flight." + leg.id)
    }

    private func airport(_ code: String, _ seconds: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: code).font(.headline)
            Text(copy.tripDate(seconds, airport: code, clock: true)).font(.title2.bold()).monospacedDigit()
            Text(copy.tripDate(seconds, airport: code, clock: false)).font(.caption).foregroundStyle(.secondary)
        }.fixedSize(horizontal: !size.isAccessibilitySize, vertical: true)
    }

    private var stays: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(copy.hotels).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(row.orderedStays) { stay in
                VStack(alignment: .leading, spacing: 8) {
                    AIStayImage(path: stay.photo).frame(height: 156).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).accessibilityHidden(true)
                    Text((stay.city == "Makkah" ? copy.makkahName : copy.madinahName) + " · " + String(stay.stars) + "★")
                        .font(.subheadline.weight(.medium))
                    Text(verbatim: row.hotel(stay)).font(.title3.bold())
                    if let name = stay.room { Text(verbatim: name) }
                    Text(copy.rooms + " " + String(item.rooms) + " · " + copy.tripCapacity + " " + String(stay.capacity))
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let meters = stay.distanceMeters {
                        let value = Measurement(value: Double(meters), unit: UnitLength.meters)
                            .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                numberFormatStyle: .number).locale(Locale(identifier: copy.language.localeIdentifier)))
                        Text(copy.tripDistance + " · " + value).font(.subheadline)
                    }
                }.accessibilityElement(children: .combine)
                .accessibilityIdentifier("iumrah.ai.rich.stay." + stay.id)
            }
        }
    }

    private var notes: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                Text(source)
                Text(copy.updated + " · " + copy.priceTime(Date(timeIntervalSince1970: Double(result.observedAt))))
                Text(copy.tripTerms)
                Text(copy.tripOnly)
            }.font(.subheadline).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label(copy.source, systemImage: "info.circle").frame(minHeight: 44)
        }
    }
}

private struct RouteStroke: View {
    var body: some View {
        HStack(spacing: 3) {
            Circle().frame(width: 5, height: 5)
            Rectangle().frame(height: 1)
            Image(systemName: "airplane").flipsForRightToLeftLayoutDirection(true)
        }.frame(minWidth: 35).foregroundStyle(.secondary).accessibilityHidden(true)
    }
}

struct AITripPrice: View {
    let row: AITripOption
    let copy: IumrahAICopy
    let expired: Bool
    var showTitle = true

    var body: some View {
        let entries = row.data.lines
        let biggest = entries.map(\.cents).max() ?? 0
        VStack(alignment: .leading, spacing: 14) {
            if showTitle { Text(copy.tripPriceTitle).font(.title2.bold()).accessibilityAddTraits(.isHeader) }
            if entries.isEmpty {
                Text(copy.tripUnavailable).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(entries) { part in
                VStack(alignment: .leading, spacing: 7) {
                    LabeledContent(copy.tripPriceLabel(part.kind)) {
                        Text(copy.amountLabel(part.cents)).monospacedDigit().foregroundStyle(.primary)
                    }
                    if part.cents > 0 && biggest > 0 {
                        let fraction = CGFloat(part.cents) / CGFloat(biggest)
                        GeometryReader { geo in
                            Capsule().fill(Color.iumrahJourneyGreen)
                                .frame(width: geo.size.width * fraction, height: 5)
                        }.frame(height: 5).accessibilityHidden(true)
                    }
                }.accessibilityElement(children: .combine)
            }
            Divider()
            LabeledContent(copy.groupEstimate) {
                Text(copy.amountLabel(row.offer.totalCents)).monospacedDigit().strikethrough(expired)
            }.font(.headline)
        }.accessibilityIdentifier("iumrah.ai.rich.breakdown")
    }
}
#endif
