#if IUMRAH_AI_PILOT
import Foundation

/// Frozen selection. The original request ID survives a lost acknowledgement,
/// dismiss/reopen and process restarts when the user has enabled history.
struct AIBookingIntent05: Identifiable, Sendable {
    let chat: String
    let turn: String
    let variant: Int
    let receipt: AIChoiceReceipt
    let option: AITripOption
    let locale: String
    let context: String
    let train: Bool
    var id: String { receipt.requestId }

    init?(chat: String, turn: String, variant: Int, journey: AIJourneyResult, choice: AIChoice, locale: String) {
        guard journey.source == .pilot, choice.valid(journey), let receipt = choice.receipt,
              let option = AITripOption.list(journey).first(where: { $0.id == receipt.offerId }) else { return nil }
        self.chat = chat
        self.turn = turn
        self.variant = variant
        self.receipt = receipt
        self.option = option
        self.locale = locale
        context = journey.context
        train = journey.fields?.train == true
    }

    /// No amount, contact information, profile or authorization fields can
    /// come from tool output. The server resolves the price from its ledger.
    struct Command: Encodable, Sendable {
        let v = 1
        let requestId, draftId, offerId, receiptId, locale, context: String
        let revision: Int
        let quoteId: String?
        let confirmed: Bool?
    }
    private func command(_ quote: String?) -> Command {
        Command(requestId: id, draftId: receipt.draftId, offerId: receipt.offerId,
                receiptId: receipt.receiptId, locale: locale, context: context,
                revision: receipt.revision, quoteId: quote, confirmed: quote == nil ? nil : true)
    }
    var preparation: Command { command(nil) }

    func confirmed(_ view: AIBookingEnvelope05, at now: Date = Date()) throws -> Command {
        try verify(view, at: now)
        guard view.details.canConfirm, let quote = view.details.quoteId else { throw AIFailure("conflict") }
        return command(quote)
    }

    func verify(_ view: AIBookingEnvelope05, expectedQuote: String? = nil, at now: Date = Date()) throws {
        let d = view.details, o = option.offer
        guard d.v == 1, d.sandbox, d.requestId == id, d.receiptId == receipt.receiptId,
              d.draftId == receipt.draftId, d.revision == receipt.revision, d.offerId == option.id,
              d.currency == "USD", d.totalCents == o.totalCents, d.perPersonCents == o.perPersonCents,
              d.expiresAt > 0, d.expiresAt <= receipt.expiresAt,
              expectedQuote == nil || expectedQuote == d.quoteId,
              d.state == .preparing || UUID(uuidString: d.quoteId ?? "") != nil
        else { throw AIFailure("changed") }
        switch d.state {
        case .committing where d.contact == nil: break
        case .ready, .committing:
            guard d.traveler == "Demo Pilgrim", let contact = d.contact, contact.utf8.count == 60,
                  contact.hasPrefix("pilgrim-"), contact.hasSuffix("@example.invalid"),
                  UUID(uuidString: String(contact.dropFirst(8).prefix(36))) != nil else { throw AIFailure("invalid") }
            guard d.validUntil > now else { throw AIFailure("expired") }
        case .booked:
            guard let r = view.record, r.isValid(at: now), r.route == o.route else { throw AIFailure("changed") }
            let b = r.booking, p = b.input.travelers
            guard b.input.startDate == o.start, b.input.endDate == o.end, b.route.originCode == o.origin,
                  b.route.outboundDestination == o.destination, b.route.returnOrigin == o.returnOrigin,
                  b.generatorTrace?.outbound.flightNumbers == o.outbound,
                  b.generatorTrace?.inbound?.flightNumbers == o.inbound,
                  b.stay.makkahNights == o.makkahNights, (b.stay.madinahNights ?? 0) == o.medinaNights,
                  b.hotelNames.makkah == o.makkahHotel, o.medinaHotel == nil || b.hotelNames.madinah == o.medinaHotel,
                  p.adults == o.adults, p.children == o.children, p.infants == o.infants, p.rooms == o.rooms,
                  (b.includedServices?.contains("haramain_train_addon") == true) == train
            else { throw AIFailure("changed") }
        case .invalid, .cancelled, .preparing: break
        }
    }
}

struct AIBookingEnvelope05: Decodable, Sendable {
    struct Details: Decodable, Sendable {
        enum Stage: String, Decodable, Sendable { case preparing, ready, committing, booked, cancelled, invalid }
        let v, revision, totalCents, perPersonCents, expiresAt: Int
        let state: Stage
        let sandbox: Bool
        let currency, requestId, draftId, offerId, receiptId: String
        let quoteId, traveler, contact: String?
        var canConfirm: Bool { state == .ready || (state == .committing && contact != nil) }
        var validUntil: Date { Date(timeIntervalSince1970: Double(expiresAt)) }
    }
    let details: Details
    let record: AITripRecord05?
    init(from decoder: Decoder) throws {
        details = try Details(from: decoder)
        record = details.state == .booked ? try AITripRecord05(from: decoder) : nil
    }
}
#endif
