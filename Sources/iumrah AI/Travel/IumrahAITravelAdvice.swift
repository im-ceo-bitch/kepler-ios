#if IUMRAH_AI_PILOT
import SwiftUI

/// Mounted only on the pilgrim's Support page. No push, background fetch,
/// model request, booking change or automatic communication.
struct IumrahAITravelAdvice: View {
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.scenePhase) private var scene
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @State private var review: IumrahAITravelReview?

    var body: some View {
        let context = IumrahAITravelContext(bookings: bookings, account: account, settings: settings)
        Group {
            if !observer, !suppressed, let scope = context.scope(observer: observer) {
                TransferPreferences(scope: scope, context: context,
                                    visible: active && scene == .active && network.status == .online && review == nil,
                                    open: { review = $0 })
                    .id(scope)
                    .opacity(scene == .active ? 1 : 0)
                    .privacySensitive()
            }
        }
        .navigationDestination(item: $review) { item in
            TransferDraftDestination(item: item).id(item)
        }
        .onChange(of: observer || suppressed) { _, hidden in
            if hidden { review = nil }
        }
    }
}

private struct TransferPreferences: View {
    @EnvironmentObject private var bookings: BookingStore
    let scope: IumrahAITravelScope
    let context: IumrahAITravelContext
    let visible: Bool
    let open: (IumrahAITravelReview) -> Void
    @AppStorage private var enabled: Bool

    init(scope: IumrahAITravelScope, context: IumrahAITravelContext, visible: Bool,
         open: @escaping (IumrahAITravelReview) -> Void) {
        self.scope = scope
        self.context = context
        self.visible = visible
        self.open = open
        _enabled = AppStorage(wrappedValue: false, scope.enabledKey)
    }

    var body: some View {
        let copy = IumrahAITravelCopy(language: scope.language)
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $enabled) {
                Text(copy.title).font(.subheadline.weight(.semibold))
            }
            .frame(minHeight: 44)
            .accessibilityHint(copy.explanation)
            .accessibilityIdentifier("iumrah.ai.travel.optIn")
            if !enabled {
                Text(copy.explanation).font(.footnote).foregroundStyle(.secondary)
            } else if visible, let value = context.advice(scope), let verified = bookings.journeyVerifiedAt[scope.bookingID] {
                let review = IumrahAITravelReview(scope: scope, reason: value.reason)
                let expiry = min(value.validUntil, verified.addingTimeInterval(180))
                TransferAdviceCard(review: review, value: value, expiry: expiry) {
                    if context.current(review) { open(review) }
                }
                .id(review)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .iumrahLiveInformationCard()
        .task(id: enabled && visible) {
            guard enabled, visible else { return }
            while !Task.isCancelled {
                await context.refresh(scope, force: false)
                do { try await Task.sleep(for: .seconds(120)) } catch { return }
            }
        }
    }
}

private struct TransferAdviceCard: View {
    let review: IumrahAITravelReview
    let value: IumrahAITransferPolicy.Advice
    let expiry: Date
    let open: () -> Void
    @AppStorage private var hiddenUntil: Double
    private var copy: IumrahAITravelCopy { .init(language: review.scope.language) }

    init(review: IumrahAITravelReview, value: IumrahAITransferPolicy.Advice,
         expiry: Date, open: @escaping () -> Void) {
        self.review = review
        self.value = value
        self.expiry = expiry
        self.open = open
        _hiddenUntil = AppStorage(wrappedValue: 0.0, review.silenceKey)
    }

    var body: some View {
        let wake = Date(timeIntervalSince1970: hiddenUntil)
        let laterLimit = review.reason.pickup.addingTimeInterval(-1800)
        let deadlines = [Date.distantPast, wake, laterLimit, expiry].sorted()
        TimelineView(.explicit(deadlines)) { _ in
            let now = Date()
            if wake <= now, now < expiry { content(canWait: now < laterLimit) }
        }
    }

    private func content(canWait: Bool) -> some View {
        let reason = review.reason
        return VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(copy.isolated(reason.flightNumber + " → " + reason.airport) + " · " + copy.localTime)
                .font(.footnote).foregroundStyle(.secondary)
            Text("Demo · " + copy.headline(reason)).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 8) {
                timeRow(copy.scheduled, reason.scheduled)
                if reason.confirmed { timeRow(copy.pickup, reason.pickup) }
                timeRow(copy.estimated, reason.estimated)
            }
            .font(.subheadline)
            if !reason.confirmed { Text(copy.unconfirmed).font(.subheadline) }
            DisclosureGroup(copy.sources) {
                VStack(spacing: 8) {
                    timeRow(copy.provider, value.providerUpdated)
                    timeRow(copy.flight, value.flightChecked)
                    timeRow(copy.itinerary, value.itineraryChecked)
                }
                .padding(.top, 8)
            }
            .font(.footnote).tint(.secondary).frame(minHeight: 44)
            Button(copy.prepare, action: open)
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("iumrah.ai.travel.prepare")
            HStack(spacing: 12) {
                if canWait {
                    Button(copy.later) { hiddenUntil = Date().addingTimeInterval(1800).timeIntervalSince1970 }
                        .accessibilityIdentifier("iumrah.ai.travel.snooze")
                }
                Button(copy.hide) { hiddenUntil = Date.distantFuture.timeIntervalSince1970 }
                    .accessibilityIdentifier("iumrah.ai.travel.hide")
            }
            .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("iumrah.ai.travel.advice")
    }

    private func timeRow(_ title: String, _ time: Date) -> some View {
        let date = copy.date(time)
        return ViewThatFits(in: .horizontal) {
            HStack {
                Text(title).foregroundStyle(.secondary).fixedSize()
                Spacer(minLength: 6)
                Text(date).fontWeight(.medium).fixedSize()
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(.secondary)
                Text(date).fontWeight(.medium)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}
#endif
