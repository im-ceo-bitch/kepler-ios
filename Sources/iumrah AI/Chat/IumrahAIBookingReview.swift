#if IUMRAH_AI_PILOT
import SwiftUI

/// A suggested action can open the itinerary only. Preparing a quote and
/// confirming a booking each require a separate user gesture.
@MainActor
struct AIBookingReview05: View {
    let intent: AIBookingIntent05
    @ObservedObject var store: IumrahAIStore
    let copy: IumrahAICopy
    let online: Bool
    let leaveReview: () -> Void

    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var preview: AIBookingEnvelope05?
    @State private var issue: String?
    @State private var asking = false
    @State private var active = true
    @State private var request: Task<Void, Never>?
    @State private var started = false

    private var row: AITripOption { intent.option }
    private var offer: AIJourneyOffer { row.offer }
    private var record: AITripRecord05? { preview?.record }
    private var amount: String { copy.amountLabel(offer.totalCents) }
    private var grant: AIGrant? {
        store.approvalGrant(chat: intent.chat, turn: intent.turn, variant: intent.variant, receiptID: intent.receipt.receiptId)
    }
    private var usable: Bool {
        online && active && phase == .active && grant != nil && request == nil
    }
    private var humanSummary: String {
        copy.journeyRoute(offer.route) + " · " + copy.dateLabel(offer.start) + " – " + copy.dateLabel(offer.end)
    }
    private var expiry: Date {
        preview?.details.validUntil ?? Date(timeIntervalSince1970: Double(offer.expiresAt))
    }
    private var refreshDates: [Date] {
        let now = Date()
        let date = record.map { bookings.aiTripDeadline05($0) } ?? expiry
        return date > now ? [now, date] : [now]
    }
    var body: some View {
        NavigationStack {
            TimelineView(.explicit(refreshDates)) { tick in
                let expired = max(tick.date, Date()) >= expiry && record == nil
                if let record, bookings.aiTrip05(record.id) == nil ||
                    !record.isValid(at: max(tick.date, Date())) || grant == nil {
                    ContentUnavailableView(IumrahAITravelCopy(language: copy.language).withdrawn,
                                           systemImage: "clock.badge.questionmark")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            if let record { success(record) }
                            itinerary
                            if let preview, let guest = preview.details.traveler, let contact = preview.details.contact {
                                DisclosureGroup {
                                    Text(verbatim: contact).font(.footnote.monospaced())
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                                } label: {
                                    Label(copy.testContact + " · " + guest, systemImage: "person.crop.circle")
                                        .font(.subheadline.weight(.medium))
                                }
                            }
                            total(expired)
                            if record == nil { Text(copy.sandboxInfo).font(.footnote).foregroundStyle(.secondary) }
                            if typeSize.isAccessibilitySize { actions(expired) }
                        }
                        .frame(maxWidth: 620, alignment: .leading)
                        .padding(.horizontal, 18).padding(.vertical, 18)
                    }
                    .safeAreaInset(edge: .bottom) {
                        if !typeSize.isAccessibilitySize {
                            actions(expired).padding(.horizontal, 18).padding(.vertical, 10)
                                .frame(maxWidth: .infinity).background(Color.iumrahPageBackground)
                        }
                    }
                }
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(copy.sandboxTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.doneLabel) { dismiss() }.disabled(request != nil)
                }
            }
            .confirmationDialog(copy.confirmTest + " · " + amount, isPresented: $asking, titleVisibility: .visible) {
                Button(copy.confirmTest) { run(.commit) }.accessibilityIdentifier("iumrah.ai.checkout.confirm")
                Button(copy.cancelPlan, role: .cancel) {}
            } message: {
                Text(humanSummary + "\n" + copy.sandboxInfo)
            }
        }
        .onAppear {
            active = true
            if !started { started = true; run(.inspect) }
        }
        .onDisappear { active = false; started = false; request?.cancel(); request = nil }
        .onChange(of: phase) { _, new in
            if new != .active { asking = false }
            else if preview == nil && issue == nil { run(.inspect) }
        }
        .onChange(of: store.paired) { _, paired in if !paired { dismiss() } }
        .sensoryFeedback(.success, trigger: record?.id) { old, new in old == nil && new != nil }
        .interactiveDismissDisabled(request != nil)
        .presentationDragIndicator(.visible)
        .tint(.primary)
        .privacySensitive()
        .opacity(phase == .active && store.paired ? 1 : 0)
    }

    private var itinerary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(copy.journeyRoute(offer.route)).font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text(copy.dateLabel(offer.start) + " – " + copy.dateLabel(offer.end)).font(.headline)
            Text(copy.party + " " + String(offer.adults + offer.children + offer.infants)
                 + " · " + copy.rooms + " " + String(offer.rooms)).foregroundStyle(.secondary)
            Divider()
            Label(offer.origin + " → " + offer.destination + " · " + offer.outbound, systemImage: "airplane.departure")
            ForEach(row.orderedStays, id: \.city) { stay in
                let days = row.dates(stay)
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.hotel(stay)).fontWeight(.medium)
                        Text(copy.dateLabel(days.0) + " – " + copy.dateLabel(days.1))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: { Image(systemName: "bed.double") }
                .accessibilityElement(children: .combine)
                if intent.train && stay.city == row.orderedStays.first?.city {
                    Label(copy.train, systemImage: "tram")
                }
            }
            Label(offer.returnOrigin + " → " + offer.origin + " · " + offer.inbound, systemImage: "airplane.arrival")
        }
        .font(.subheadline)
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
    private func total(_ expired: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(copy.testTotal).font(.headline)
            Text(amount).font(.largeTitle.bold()).monospacedDigit().strikethrough(expired || issue == "changed")
            Text(copy.perPerson + " · " + copy.amountLabel(offer.perPersonCents)).font(.subheadline)
            if record == nil, preview?.details.canConfirm == true {
                Label(expired ? copy.expiredPrice : copy.priceThrough + " " + copy.priceTime(expiry),
                      systemImage: "clock").font(.footnote).foregroundStyle(.secondary)
            }
            DisclosureGroup(copy.tripPriceTitle) {
                AITripPrice(row: row, copy: copy, expired: expired, showTitle: false).padding(.top, 14)
            }.padding(.top, 10)
        }
    }
    private func success(_ item: AITripRecord05) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(copy.testCreated + " " + item.numberLabel, systemImage: "checkmark.circle.fill")
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(copy.awaitCheck).font(.headline)
            Text(verbatim: item.id).font(.subheadline.monospaced()).textSelection(.enabled)
        }
        .accessibilityIdentifier("iumrah.ai.checkout.booked")
        .transition(reduce ? .identity : .opacity.combined(with: .move(edge: .top)))
    }
    private func actions(_ expired: Bool) -> some View {
        VStack(spacing: 8) {
            if request != nil {
                HStack { ProgressView(); Text(copy.tripCheck) }.frame(minHeight: 56)
            } else if let record, issue == nil {
                Button(copy.showTrips) { open(record, care: false) }.buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("iumrah.ai.checkout.trips")
                Button(copy.contactCare) { open(record, care: true) }.frame(minHeight: 44)
                    .accessibilityIdentifier("iumrah.ai.checkout.care")
            } else if let issue, ["expired","changed","conflict","invalid","cancelled","disabled"].contains(issue) {
                Text(explanation(issue)).font(.callout)
                Button(copy.doneLabel) { dismiss() }.buttonStyle(IumrahPrimaryButtonStyle())
            } else if issue == nil, let preview, preview.details.canConfirm && !expired {
                if preview.details.state == .committing { Text(copy.statusUnclear).font(.footnote) }
                Button(online ? copy.confirmTest : copy.noNetwork) { asking = true }
                    .buttonStyle(IumrahPrimaryButtonStyle()).disabled(!usable)
                    .accessibilityIdentifier("iumrah.ai.checkout.ask")
                if preview.details.state == .ready {
                    Button(copy.cancelTest) { run(.cancel) }.frame(minHeight: 44).disabled(!usable)
                        .accessibilityIdentifier("iumrah.ai.checkout.cancel")
                }
            } else {
                Text(expired && preview?.details.state == .ready ? copy.expiredPrice : copy.statusUnclear).font(.callout)
                Button(online ? copy.checkStatus : copy.noNetwork) { run(.inspect) }
                    .buttonStyle(IumrahPrimaryButtonStyle()).disabled(!usable)
                    .accessibilityIdentifier("iumrah.ai.checkout.status")
            }
        }
        .font(.callout.weight(.semibold)).multilineTextAlignment(.center)
        .frame(maxWidth: 620)
    }
    private func explanation(_ code: String) -> String {
        switch code {
        case "disabled": return copy.testDisabled
        case "expired": return copy.expiredPrice
        case "cancelled": return copy.testCancelled
        default: return copy.tripUpdated
        }
    }
    private func open(_ record: AITripRecord05, care: Bool) {
        guard record.isValid(), grant != nil else { issue = "expired"; return }
        let opened = care ? bookings.openAICare(id: record.id, chrome: chrome) :
            bookings.openAITrip(id: record.id, chrome: chrome)
        if opened { leaveReview(); dismiss() }
        else { issue = "unavailable" }
    }

    private enum Operation { case inspect, commit, cancel }
    private func run(_ operation: Operation) {
        guard usable, let grant, operation == .inspect || preview?.details.canConfirm == true else { return }
        let frozen = preview
        let service = IumrahAIConnection.shared
        issue = nil
        request = Task { @MainActor in
            defer { request = nil }
            do {
                let value: AIBookingEnvelope05
                switch operation {
                case .inspect:
                    // Read first, even after expiry. The booking may exist
                    // despite a previous transport failure.
                    var known: AIBookingEnvelope05?
                    do { known = try await service.checkoutStatus(intent, grant: grant) }
                    catch let error as AIFailure where error.code == "missing" { known = nil }
                    if let known { try intent.verify(known, expectedQuote: frozen?.details.quoteId) }
                    if let known, known.details.state != .preparing { value = known }
                    else {
                        try Task.checkCancellation()
                        guard self.grant?.token == grant.token, active, phase == .active,
                              frozen == nil, Date().timeIntervalSince1970 < Double(offer.expiresAt)
                        else { throw AIFailure("expired") }
                        value = try await service.prepareBooking(intent, grant: grant)
                    }
                case .commit:
                    guard let frozen, self.grant?.token == grant.token, phase == .active else { return }
                    value = try await service.commitBooking(intent, preview: frozen, grant: grant)
                case .cancel:
                    guard let frozen, self.grant?.token == grant.token, phase == .active else { return }
                    value = try await service.cancelBooking(intent, preview: frozen, grant: grant)
                }
                try Task.checkCancellation()
                try intent.verify(value, expectedQuote: frozen?.details.quoteId)
                guard active, self.grant?.token == grant.token else { return }
                if let record = value.record {
                    try bookings.installAITrip(record, scope: store.pilotScope, grant: grant)
                    store.markBooking(record.id, chat: intent.chat, turn: intent.turn,
                                      variant: intent.variant, receiptID: intent.receipt.receiptId)
                }
                switch value.details.state {
                case .cancelled: issue = "cancelled"
                case .invalid: issue = "changed"
                case .preparing: issue = "pending"
                case .committing where !value.details.canConfirm: issue = "pending"
                default: break
                }
                withAnimation(reduce ? nil : .easeOut(duration: 0.23)) { preview = value }
            } catch {
                guard active, !Task.isCancelled else { return }
                let code = (error as? AIFailure)?.code ?? "unavailable"
                if code == "unpaired" {
                    if self.grant?.token == grant.token { store.clearSession() }
                    dismiss()
                } else if operation != .inspect && !["expired","changed","disabled"].contains(code) {
                    issue = "pending"
                } else { issue = code }
            }
        }
    }
}
#endif
