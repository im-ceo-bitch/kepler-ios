#if IUMRAH_AI_PILOT
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum AIMessageAction {
    case hotelOrder(String, [Int], Int)
    case suggestion(AISuggestedAction.Kind)
    case reuse, retry, regenerate, feedback(Bool?), variant(Int), editJourney, trip(String?)
}

/// No subscription to the transcript store. Old answers stay untouched when a
/// new token arrives or when a draft or a bookmark changes.
struct IumrahAIMessage: View, Equatable {
    let turn: AIAnswer
    let copy: IumrahAICopy
    let last: Bool
    let live: Bool
    let searching: Bool
    let animate: Bool
    let mayRequest: Bool
    let mayPlan: Bool
    let earlierPlan: Bool
    let maySelectVariant: Bool
    let act: (AIMessageAction) -> Void

    @Environment(\.dynamicTypeSize) private var size
    @State private var copied = false
    @State private var copyWork: Task<Void, Never>?
    @State private var sourceOpen = false

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.turn == rhs.turn && lhs.last == rhs.last && lhs.live == rhs.live &&
        lhs.searching == rhs.searching && lhs.animate == rhs.animate &&
        lhs.mayRequest == rhs.mayRequest && lhs.mayPlan == rhs.mayPlan && lhs.earlierPlan == rhs.earlierPlan &&
        lhs.maySelectVariant == rhs.maySelectVariant && lhs.copy.language == rhs.copy.language
    }

    private func destination(_ kind: AISuggestedAction.Kind) -> (String, String) {
        switch kind {
        case .review: return (copy.checkPlan, "list.bullet.rectangle")
        case .edit: return (copy.editJourney, "slider.horizontal.3")
        case .trips: return (copy.showTrips, "suitcase")
        case .care: return (copy.contactCare, "bubble.left.and.bubble.right")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            question.padding(.bottom, 5)
            if let hotels = turn.hotels, turn.complete, turn.error == nil { catalogue(hotels) }
            if !turn.text.isEmpty {
                IumrahAIMarkdown(text: turn.text, complete: turn.complete || turn.error != nil,
                                 turnID: turn.id, isAnswer: turn.complete && turn.error == nil && turn.city == nil)
                    .id(turn.variantIndex)
            }
            if let plan = turn.journey, turn.complete {
                if earlierPlan {
                    Label(copy.tripOld, systemImage: "clock.arrow.circlepath")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .accessibilityIdentifier("iumrah.ai.plan.previous")
                }
                if let rich = plan.rich {
                    AITripDeck(result: plan, choice: turn.choice, copy: copy, enabled: mayPlan,
                               open: { act(.trip($0)) }, edit: { act(.editJourney) }, earlier: earlierPlan)
                        .id(rich.draftId + "-" + String(rich.revision) + "-" + String(turn.variantIndex))
                } else {
                    AIJourneySummary(result: plan, copy: copy, enabled: mayPlan, edit: { act(.editJourney) }, earlier: earlierPlan)
                        .id("journey-" + String(turn.variantIndex))
                }
            }
            if let action = turn.suggestion, last, turn.complete, turn.error == nil {
                let link = destination(action.kind)
                Button { act(.suggestion(action.kind)) } label: {
                    Label(link.0, systemImage: link.1)
                        .font(.headline).multilineTextAlignment(.leading)
                        .padding(.horizontal, 20).padding(.vertical, 12).frame(minHeight: 52)
                        .background(Color.iumrahRaisedBackground, in: Capsule())
                }
                .buttonStyle(.plain).disabled(!mayPlan)
                .accessibilityIdentifier("iumrah.ai.suggest." + action.kind.rawValue)
            }
            if let id = turn.bookingID {
                Label(copy.sandboxTitle + " · " + id, systemImage: "checkmark.circle")
                    .font(.callout.weight(.medium)).textSelection(.enabled)
            }
            if live && turn.text.isEmpty {
                HStack(spacing: 10) {
                    AIMark(moving: animate).frame(width: 26, height: 26)
                    Text(searching ? copy.searching : (turn.manualQuery != nil ? copy.journeyProgress : copy.thinking))
                        .font(.callout).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("iumrah.ai.progress")
            }
            if let error = turn.error { failure(error) }
            if !live && (turn.complete || !turn.text.isEmpty || turn.hotels != nil || turn.variantCount > 1) {
                actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: turn.variantIndex) { _, _ in clearTemporaryState() }
        .onDisappear { clearTemporaryState() }
    }

    private var question: some View {
        Text(verbatim: turn.question)
            .font(.body)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 12).padding(.horizontal, 16)
            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
            .contextMenu {
                Button(copy.copyQuestion, systemImage: "doc.on.doc") { copyText(turn.question, formatted: false) }
                if turn.city == nil && turn.manualQuery == nil { Button(copy.reuse, systemImage: "text.insert") { act(.reuse) } }
            }
            .accessibilityAction(named: Text(copy.copyQuestion)) { copyText(turn.question, formatted: false) }
            .accessibilityIdentifier("iumrah.ai.question." + turn.id)
            .padding(.leading, size.isAccessibilitySize ? 10 : 42)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func catalogue(_ hotels: [IumrahAIHotel]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(copy.hotels).font(.headline).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier((turn.complete && turn.error == nil && turn.city != nil
                    ? "iumrah.ai.catalogResult." + (turn.city ?? "") + "." : "iumrah.ai.hotelList.") + turn.id)
            if hotels.isEmpty { Text(copy.empty).foregroundStyle(.secondary) }
            if !hotels.isEmpty {
                IumrahAIHotelDeck(hotels: hotels, copy: copy, sort: turn.hotelSort) { order, positions in
                    act(.hotelOrder(order, positions, turn.variantIndex))
                }
                .id(turn.variantIndex)
            }
            DisclosureGroup(isExpanded: $sourceOpen) {
                Text(copy.catalogueInfo).font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } label: {
                Label(copy.source, systemImage: "book.closed")
                    .font(.subheadline.weight(.medium)).frame(minHeight: 44)
            }
            .tint(.secondary)
            .accessibilityIdentifier("iumrah.ai.source." + turn.id)
        }
    }

    private func failure(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(copy.error(error)).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("iumrah.ai.issue." + turn.id)
            if last && error != "private_input" {
                Button { act(.retry) } label: {
                    Label(copy.retry, systemImage: "arrow.clockwise").font(.callout.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain).disabled(!mayRequest)
                .accessibilityIdentifier("iumrah.ai.retry")
            }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 4) {
            if turn.variantCount > 1 {
                HStack(spacing: 4) {
                    icon("chevron.backward", copy.previous) { act(.variant(turn.variantIndex - 1)) }
                        .disabled(turn.variantIndex == 0)
                    Text("\(turn.variantIndex + 1) / \(turn.variantCount)").monospacedDigit().font(.footnote)
                    icon("chevron.forward", copy.next) { act(.variant(turn.variantIndex + 1)) }
                        .disabled(turn.variantIndex + 1 >= turn.variantCount)
                }
                .disabled(!maySelectVariant)
            }
            HStack(spacing: 2) {
                if !turn.text.isEmpty || turn.hotels?.isEmpty == false {
                    icon(copied ? "checkmark" : "doc.on.doc", copied ? copy.copied : copy.copyAnswer) {
                        copyText(turn.text, formatted: true)
                    }
                    .sensoryFeedback(.success, trigger: copied) { _, on in on }
                    .accessibilityIdentifier("iumrah.ai.copy." + turn.id)
                }
                if turn.complete {
                    reaction(true)
                    reaction(false)
                }
                if last && turn.complete && turn.city == nil && turn.variantCount < 10 {
                    icon("arrow.triangle.2.circlepath", copy.again) { act(.regenerate) }
                        .disabled(!mayRequest)
                        .accessibilityIdentifier("iumrah.ai.regenerate")
                }
                if turn.city == nil && turn.manualQuery == nil {
                    Menu {
                        if !turn.text.isEmpty { copyOptions }
                        Button(copy.reuse, systemImage: "text.insert") { act(.reuse) }
                    } label: { glyph("ellipsis") }
                    .accessibilityLabel(copy.moreActions)
                }
            }
        }
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: turn.feedback)
    }

    private func reaction(_ up: Bool) -> some View {
        let selected = turn.feedback == up
        let symbol = up ? "hand.thumbsup" : "hand.thumbsdown"
        return icon(symbol + (selected ? ".fill" : ""), up ? copy.helpful : copy.unhelpful) {
            act(.feedback(selected ? nil : up))
        }
        .foregroundStyle(selected ? Color.primary : .secondary)
        .accessibilityHint(copy.localRating)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier((up ? "iumrah.ai.helpful." : "iumrah.ai.unhelpful.") + turn.id)
    }

    @ViewBuilder private var copyOptions: some View {
        Button(copy.copyAnswer, systemImage: "doc.on.doc") { copyText(turn.text, formatted: true) }
        Button(copy.copyFormat, systemImage: "textformat") { copyText(turn.text, formatted: false) }
    }

    private func glyph(_ systemName: String) -> some View {
        Image(systemName: systemName).font(.system(size: 16, weight: .medium))
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
    private func icon(_ name: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { glyph(name) }.accessibilityLabel(title)
    }

    private func clearTemporaryState() {
        copyWork?.cancel()
        copyWork = nil
        copied = false
        sourceOpen = false
    }
    private func copyText(_ source: String, formatted: Bool) {
        copyWork?.cancel()
        var lines = turn.orderedHotels.map(\.name)
        if let journey = turn.journey {
            if earlierPlan { lines.append(copy.tripOld) }
            if journey.expired(at: Date()) { lines.append(copy.expiredPrice) }
            lines.append(journey.source == .pilot ? "Kepler · " + copy.testData : "Kepler")
            for offer in journey.offers {
                lines.append([offer.outbound, offer.inbound, offer.makkahHotel, offer.medinaHotel]
                    .compactMap { $0 }.joined(separator: " · "))
                let expiry = min(offer.expiresAt, journey.expiresAt ?? offer.expiresAt)
                let until = Date(timeIntervalSince1970: Double(expiry))
                lines.append(copy.groupEstimate + " · " + copy.amountLabel(offer.totalCents) + " · "
                             + copy.priceThrough + " " + copy.priceTime(until))
            }
        }
        let names = lines
        copyWork = Task { @MainActor in
            let plain: String
            if formatted {
                let body = await Task.detached(priority: .userInitiated) {
                    AIMarkdownDocument.plainText(source)
                }.value
                plain = (names + [body]).filter { !$0.isEmpty }.joined(separator: "\n")
            } else { plain = source }
            guard !Task.isCancelled, !plain.isEmpty else { return }
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: plain]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
            copied = true
            UIAccessibility.post(notification: .announcement, argument: copy.copied)
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
            copied = false
        }
    }
}
#endif
