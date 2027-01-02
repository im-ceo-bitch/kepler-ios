#if IUMRAH_AI_PILOT
import SwiftUI

/// Single contextual suggestion in the existing chat. Unlike a transcript
/// message it disappears when permission or freshness is lost.
@MainActor
struct CompanionNudge07: View {
    @ObservedObject var memory: CompanionMemory07
    let visible: Bool
    let online: Bool
    let compact: Bool
    let open: (CompanionIntent07) -> Void
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.scenePhase) private var scene
    @State private var checkFailed = false
    @State private var clock = Date.now
    private var feed: TripFeed07 { .init(bookings: bookings, account: account, settings: settings) }
    private var eligible: Bool { visible && online && memory.current && memory.choice.enabled &&
        !observer && !suppressed && scene == .active }
    private var scope: TripFeed07Scope? { eligible ? feed.scope(observer: observer) : nil }
    private var words: CompanionCopy07 { .init(language: settings.language) }
    private var copy: IumrahAICopy { .init(language: settings.language) }

    var body: some View {
        let now = max(clock, Date())
        let selected = scope
        let data = selected.flatMap { feed.snapshot($0, online: online, now: now) }
        VStack(spacing: 0) {
            if let selected, let data, !checkFailed, let reason = CompanionPolicy07.suggestion(data, now: now) {
                let key = CompanionMemory07.reasonKey(selected, reason)
                if !memory.choice.hidden(key, now: now) {
                    suggestion(reason, now: now, data: data, scope: selected, key: key)
                }
            } else if !compact {
                Button { open(.overview) } label: {
                    Label(words.myTrip, systemImage: "calendar.badge.clock")
                        .font(.callout.weight(.semibold)).frame(minHeight: 44)
                }.accessibilityIdentifier("iumrah.ai.companion.open")
            }
        }
        .task(id: eligible) {
            guard eligible else { return }
            if scope == nil { _ = await bookings.refreshAITrips05() }
        }
        .task(id: selected) {
            checkFailed = false
            guard let selected, eligible else { return }
            let ok = await feed.refresh(selected)
            guard !Task.isCancelled, eligible, selected == scope else { return }
            checkFailed = !ok
        }
        .task(id: data?.validUntil) {
            guard let limit = data?.validUntil else { return }
            while eligible && !Task.isCancelled {
                let now = Date()
                let minute = CompanionPolicy07.calendar.dateInterval(of: .minute, for: now)?.end ?? now.addingTimeInterval(60)
                let mutedUntil = memory.choice.until ?? minute
                let deadline = min(limit, minute, mutedUntil > now ? mutedUntil : minute)
                do { try await Task.sleep(for: .seconds(max(0.05, deadline.timeIntervalSinceNow))) } catch { return }
                clock = Date()
                if clock >= limit { return }
            }
        }
    }

    private func suggestion(_ reason: CompanionPolicy07.Reason, now: Date, data: TripFeed07Snapshot,
                            scope: TripFeed07Scope, key: String) -> some View {
        let target: CompanionIntent07 = {
            if case let .event(event) = reason, event.dateLocal != CompanionPolicy07.day(now) { return .tomorrow }
            return .overview
        }()
        return HStack(spacing: 8) {
            Button {
                guard eligible, let fresh = feed.snapshot(scope, online: online),
                      CompanionPolicy07.suggestion(fresh, now: .now) == reason else { return }
                open(target)
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    if case let .event(event) = reason {
                        Text(words.title(reason, at: now)).font(.subheadline.weight(.semibold))
                        Text(verbatim: event.title).font(.headline).lineLimit(compact ? 1 : 3)
                        if !compact { Text(words.zone).font(.footnote).foregroundStyle(.secondary) }
                    } else {
                        Text(IumrahNavigationCopy.phase(settings.language, data.phase)).font(.headline)
                        if !compact { Text(words.title(reason, at: now)).font(.subheadline) }
                    }
                    if !compact { Text("Kepler · " + copy.testData).font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .multilineTextAlignment(.leading).contentShape(Rectangle())
            }
            .accessibilityIdentifier("iumrah.ai.companion.event")
            Menu {
                Button(words.why, systemImage: "info.circle") { open(target) }
                Button(words.later, systemImage: "clock") {
                    guard eligible else { return }
                    memory.update { $0.mute(key, now: .now) }
                }
                Button(words.preferences, systemImage: "slider.horizontal.3") { open(.preferences) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Circle())
            }.accessibilityLabel(copy.moreActions)
        }
        .buttonStyle(.plain)
        .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, compact ? 6 : 15)
        .foregroundStyle(Color.iumrahInk)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .frame(maxWidth: 540).privacySensitive()
    }
}
#endif
