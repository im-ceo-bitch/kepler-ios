#if IUMRAH_AI_PILOT
import SwiftUI

/// One foreground sheet. The itinerary, editable Care draft and guides are
/// deliberately outside the message archive and the provider conversation.
@MainActor
struct CompanionHub07: View {
    let intent: CompanionIntent07
    @ObservedObject var memory: CompanionMemory07
    let route: (TripFeed07Scope?, IumrahTripPanel, Bool) -> Void

    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @State private var once = false
    @State private var onceScope: String?
    @State private var careBuffer = CompanionDraft07()
    @State private var tomorrow = false
    @State private var refreshing = false
    @State private var failed = false
    @State private var request = 0
    @State private var turn = UUID()
    @State private var tick = Date()
    @State private var checked: TripFeed07Scope?
    @State private var confirmation = false
    @State private var path: [CompanionIntent07] = []
    @State private var retained: TripFeed07Scope?

    private var language: AppSettingsStore.Language { settings.language }
    private var words: CompanionCopy07 { .init(language: language) }
    private var copy: IumrahAICopy { .init(language: language) }
    private var feed: TripFeed07 { .init(bookings: bookings, account: account, settings: settings) }
    private var recheck: TripTipRecheck07? { .init(load.scope, memory.choice) }
    private var authorized: Bool { active && !observer && !suppressed && memory.current }
    private var visible: Bool { authorized && scene == .active }
    private var online: Bool { network.status != .offline }
    // Temporary consent is tied to the first authorized trip. Never let a
    // disappearing guest proof silently switch the sheet to another booking.
    private var candidate: TripFeed07Scope? {
        guard showingTrip && visible && (memory.choice.enabled || once) else { return nil }
        return feed.scope(observer: observer)
    }
    private var consent: Bool {
        visible && (memory.choice.enabled || (once && (onceScope == nil || candidate?.namespace == onceScope)))
    }
    private var selected: TripFeed07Scope? { consent ? candidate : nil }
    private var now: Date { max(tick, Date()) }
    private var day: String { CompanionPolicy07.day(now, next: tomorrow) }
    private var snapshot: TripFeed07Snapshot? {
        guard let scope = selected else { return nil }
        return feed.snapshot(scope, online: online && checked == scope && !refreshing && !failed, now: now)
    }
    private var showingTrip: Bool {
        switch intent {
        case .overview, .today, .tomorrow, .care, .documents: return true
        default: return false
        }
    }
    private struct Load: Hashable {
        let scope: TripFeed07Scope?
        let enabled, tomorrow: Bool
        let request: Int
    }
    private var load: Load {
        let allowed = showingTrip && consent && online
        return Load(scope: allowed ? selected : nil, enabled: allowed, tomorrow: tomorrow, request: request)
    }
    init(intent: CompanionIntent07, memory: CompanionMemory07,
         route: @escaping (TripFeed07Scope?, IumrahTripPanel, Bool) -> Void) {
        self.intent = intent
        self.memory = memory
        self.route = route
        _tomorrow = State(initialValue: intent == .tomorrow)
    }

    var body: some View {
        let deadline = snapshot?.validUntil ?? selected?.validUntil
        let key = load
        let planned = recheck
        return NavigationStack(path: $path) {
            Group {
                switch intent {
                case .knowledge: Knowledge07View(language: language)
                case .visa: Knowledge07Detail(language: language, topic: .visa)
                case .rituals: Knowledge07Detail(language: language, topic: .rituals)
                case .preferences: preferences
                case .privateInput:
                    ContentUnavailableView(words.sensitive, systemImage: "lock.shield")
                case .documents: documents
                case .care: care
                default: overview
                }
            }
            .navigationDestination(for: CompanionIntent07.self) { item in
                switch item {
                case .preferences: preferences
                case .knowledge: Knowledge07View(language: language)
                case .documents: documents
                case .care: care
                default: EmptyView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.doneLabel) { dismiss() }.accessibilityIdentifier("iumrah.ai.companion.done")
                }
            }
        }
        .privacySensitive()
        .opacity(visible ? 1 : 0)
        .onAppear { memory.restore() }
        .onChange(of: authorized) { _, ok in if !ok { dismiss() } }
        .onChange(of: scene) { _, phase in if phase != .active { checked = nil } }
        .onChange(of: memory.choice.enabled) { _, enabled in
            once = false
            onceScope = nil
            if !enabled { retained = nil; careBuffer = .init() }
        }
        .onChange(of: candidate) { _, new in
            guard visible else { return }
            if once, onceScope == nil { onceScope = new?.namespace }
            if once, let onceScope, onceScope != new?.namespace {
                self.onceScope = nil
                once = false
            }
            if let retained, retained != new { self.retained = nil; path.removeAll() }
            if careBuffer.scope != new { careBuffer = .init() }
        }
        .task(id: key) { await refresh(key) }
        .task(id: planned) {
            guard let planned, await planned.wait(), planned == recheck, !refreshing else { return }
            checked = nil
            request &+= 1
        }
        .task(id: deadline) {
            guard let deadline else { return }
            while visible && !Task.isCancelled {
                let next = CompanionPolicy07.calendar.dateInterval(of: .minute, for: .now)?.end ?? Date().addingTimeInterval(60)
                do { try await Task.sleep(for: .seconds(max(0.05, min(next, deadline).timeIntervalSinceNow))) }
                catch { return }
                tick = .now
                if tick >= deadline { return }
            }
        }
    }

    private func refresh(_ key: Load) async {
        // A cancelled on-appear task can start after the next day has
        // already been selected. It cannot clear the current check or spinner.
        guard !Task.isCancelled, load == key else { return }
        let id = UUID()
        turn = id
        refreshing = key.enabled
        checked = nil
        failed = false
        guard key.enabled else { return }
        defer { if turn == id { refreshing = false; tick = .now } }
        if let scope = key.scope {
            let ok = await feed.refresh(scope, force: true)
            guard !Task.isCancelled, id == turn, key == load else { return }
            if ok { checked = scope } else { failed = true }
        } else {
            let ok = await bookings.refreshAITrips05(force: true)
            guard !Task.isCancelled, id == turn, key == load else { return }
            failed = !ok
        }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !consent { permission }
                else if let scope = selected, let data = snapshot {
                    summary(data)
                    if data.phase == .travel || data.phase == .ready {
                        dayPicker
                        Text(copy.dateLabel(day) + " · " + words.zone).font(.footnote).foregroundStyle(.secondary)
                    }
                    if refreshing { ProgressView(copy.recheck).frame(minHeight: 52) }
                    else {
                        if !data.isFresh || ((data.phase == .travel || data.phase == .ready) && !data.itineraryFresh) {
                            Label(words.historyOnly, systemImage: "clock.arrow.circlepath").font(.subheadline.weight(.medium))
                                .accessibilityIdentifier("iumrah.ai.companion.saved")
                        }
                        agenda(data, scope)
                        checkedLabel(data)
                    }
                    if let active = selected, active == scope {
                        routeButton(active, schedule: data.phase == .travel || data.phase == .ready)
                    }
                } else if refreshing { ProgressView(copy.recheck) }
                else {
                    Text(failed || !online || selected != nil ? words.checkFailed : words.noTrip)
                        .font(.body).foregroundStyle(.secondary)
                    routeButton(nil, schedule: false)
                }
                if consent && !refreshing && online {
                    Button { request &+= 1 } label: { Label(copy.refresh, systemImage: "arrow.clockwise").frame(minHeight: 44) }
                        .disabled(!online)
                        .accessibilityIdentifier("iumrah.ai.companion.refresh")
                }
                VStack(spacing: 0) {
                    row(.documents, IumrahNavigationCopy.documents(language), "doc.text")
                    Divider()
                    row(.care, copy.tripSupport, "bubble.left.and.bubble.right")
                    Divider()
                    row(.knowledge, words.guide, "book")
                    Divider()
                    row(.preferences, words.preferences, "slider.horizontal.3")
                }
                if memory.failed { Text(copy.error("storage")).font(.footnote) }
            }
            .frame(maxWidth: 556, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(words.myTrip)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { path.append(.preferences) } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel(words.preferences)
                    .accessibilityIdentifier("iumrah.ai.companion.settings")
            }
        }
    }

    // A segmented control truncates large accessibility text. A native
    // menu retains the same selection and exposes the full labels to VoiceOver.
    private var dayPicker: some View {
        let field = Picker(words.myTrip, selection: $tomorrow) {
            Text(words.today).tag(false)
            Text(words.tomorrow).tag(true)
        }
        return Group {
            if typeSize.isAccessibilitySize {
                field.pickerStyle(.menu).frame(minHeight: 44)
            } else {
                field.pickerStyle(.segmented).frame(minHeight: 44)
            }
        }
        .accessibilityIdentifier("iumrah.ai.companion.day")
        .sensoryFeedback(.selection, trigger: tomorrow)
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(words.permission).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(words.checkOnce) {
                guard visible else { return }
                onceScope = feed.scope(observer: observer)?.namespace
                once = true
            }.buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("iumrah.ai.companion.once")
            Toggle(words.tips, isOn: memory.bind(\.enabled)).font(.headline).frame(minHeight: 48)
                .accessibilityIdentifier("iumrah.ai.companion.optin")
            if memory.failed { Text(copy.error("storage")).font(.footnote) }
        }.padding(.vertical, 8)
    }

    private func row(_ intent: CompanionIntent07, _ title: String, _ icon: String) -> some View {
        Button {
            if intent == .documents || intent == .care { retained = selected }
            path.append(intent)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.body.weight(.medium)).frame(width: 44, height: 44)
                    .background(Color.secondary.opacity(0.10), in: Circle()).accessibilityHidden(true)
                Text(title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }.frame(minHeight: 68).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("iumrah.ai.companion." + intent.rawValue)
    }

    private func summary(_ data: TripFeed07Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Kepler · " + copy.testData + " · " + data.numberLabel).font(.footnote).foregroundStyle(.secondary)
            Text(copy.dateLabel(data.startDate) + " – " + copy.dateLabel(data.endDate)).font(.title3.bold())
            Text(IumrahNavigationCopy.phase(language, data.phase)).font(.subheadline).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func agenda(_ data: TripFeed07Snapshot, _ scope: TripFeed07Scope) -> some View {
        let instant = now
        let day = CompanionPolicy07.day(instant, next: tomorrow)
        let rows = CompanionPolicy07.events(data, day: day)
        let reason = CompanionPolicy07.suggestion(data, now: instant)
        let activeReason = reason.flatMap { item -> CompanionPolicy07.Reason? in
            if memory.choice.enabled && !(item.scheduleBased ? memory.choice.showSchedule : memory.choice.showStatus) { return nil }
            if case .event(let event) = item, event.dateLocal != day { return nil }
            if case .returnDay = item, tomorrow { return nil }
            return item
        }
        let key = activeReason.map { CompanionMemory07.reasonKey(scope, $0) } ?? ""
        let hidden = memory.choice.hidden(key, now: now)
        if let activeReason, !hidden {
            highlight(activeReason, scope: scope, key: key)
        }
        if hidden {
            Button(words.resume) { memory.update { $0.resume(key) } }.frame(minHeight: 44)
        }
        if data.phase != .travel && data.phase != .ready && (intent == .today || intent == .tomorrow) {
            Text(words.noPlan).foregroundStyle(.secondary)
        }
        if data.phase == .travel || data.phase == .ready {
            if data.itineraryObservedAt == nil { Text(words.noPlan).foregroundStyle(.secondary) }
            else if rows.isEmpty { Text(words.emptyDay).foregroundStyle(.secondary) }
            else {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(rows) { event in
                        if hidden || activeReason != .event(event) { line(event) }
                    }
                }
            }
        }
    }

    private func line(_ e: TripFeed07Event) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text((e.timeLocal ?? words.missingTime) + " · " + words.state(e.executionState)).font(.subheadline.weight(.semibold))
            Text(verbatim: e.title).font(.headline)
            if !e.location.isEmpty { Label(e.location, systemImage: "mappin").font(.subheadline).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }

    private func isTransfer(_ event: TripFeed07Event, scope: TripFeed07Scope) -> Bool {
        let kind = event.kind?.lowercased() ?? ""
        if kind.isEmpty {
            return event.id == scope.bookingID + "-hotel-transfer" || event.id == scope.bookingID + "-airport-transfer"
        }
        return ["hoteltransfer","hotel_transfer","airport_pickup","transfer","airporttransfer","airport_transfer"].contains(kind)
    }

    private func relative(_ event: TripFeed07Event) -> String? {
        guard let time = event.timeLocal else { return nil }
        let parts = time.split(separator: ":").compactMap { Int($0) }
        let calendar = CompanionPolicy07.calendar
        let current = now
        guard parts.count == 2,
              let base = calendar.date(byAdding: .day, value: tomorrow ? 1 : 0, to: current),
              let stamp = calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: base),
              stamp > current else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.calendar = calendar
        return formatter.localizedString(for: stamp, relativeTo: current)
    }

    private func highlight(_ reason: CompanionPolicy07.Reason, scope: TripFeed07Scope, key: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if case let .event(event) = reason {
                let transfer = isTransfer(event, scope: scope)
                let status = words.state(event.executionState)
                Label(transfer ? copy.tripTransfer + " · " + status : status,
                      systemImage: transfer ? "car" : "calendar.badge.clock")
                    .font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text(event.timeLocal ?? words.missingTime)
                    .font(.largeTitle.bold()).monospacedDigit()
                if let relative = relative(event) { Text(relative).font(.subheadline).foregroundStyle(.white.opacity(0.78)) }
                Text(verbatim: event.title).font(.title3.bold())
                if !event.location.isEmpty {
                    Label(event.location, systemImage: "mappin").foregroundStyle(.white.opacity(0.82))
                }
                if transfer && event.executionState == "planned" {
                    Text(words.unconfirmed).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(.white.opacity(0.85))
                }
                if scope.canChat {
                    Button {
                        guard selected == scope, let data = snapshot, data.itineraryFresh, scope.canChat,
                              CompanionPolicy07.suggestion(data, now: .now) == reason else { return }
                        retained = scope
                        path.append(.care)
                    } label: {
                        Text(transfer ? words.clarify : copy.tripSupport).font(.headline).multilineTextAlignment(.center)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .foregroundStyle(.black).background(.white, in: Capsule())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("iumrah.ai.companion.clarify")
                }
            } else {
                Text(words.title(reason, at: now)).font(.title3.weight(.semibold))
            }
            DisclosureGroup(words.why) {
                if case .event = reason { Text(words.firstEvent).frame(maxWidth: .infinity, alignment: .leading) }
                else { Text(words.basedOn).frame(maxWidth: .infinity, alignment: .leading) }
            }.tint(.white).font(.subheadline).frame(minHeight: 44)
            if memory.choice.enabled {
                HStack {
                    Button {
                        dismissSuggestion(reason, scope, key, later: true)
                    } label: { Label(words.later, systemImage: "clock").font(.subheadline).frame(minHeight: 44) }
                        .accessibilityIdentifier("iumrah.ai.companion.snooze")
                    Spacer(minLength: 4)
                    Button {
                        dismissSuggestion(reason, scope, key, later: false)
                    } label: { Image(systemName: "eye.slash").frame(width: 44, height: 44) }
                        .accessibilityLabel(words.hideTip).accessibilityIdentifier("iumrah.ai.companion.hide")
                }.buttonStyle(.plain)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .foregroundStyle(.white).background(Color(white: 0.075), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .accessibilityIdentifier("iumrah.ai.companion.recommendation")
    }

    private func dismissSuggestion(_ reason: CompanionPolicy07.Reason, _ scope: TripFeed07Scope,
                                   _ key: String, later: Bool) {
        guard memory.choice.enabled, selected == scope, let current = snapshot,
              CompanionPolicy07.suggestion(current, now: .now) == reason else { return }
        IumrahHaptics.selection()
        withAnimation(reduce ? nil : .easeInOut(duration: 0.2)) {
            memory.update {
                if later { $0.postpone(key, scope: scope.namespace, schedule: reason.scheduleBased, now: .now) }
                else { $0.hide(key) }
            }
        }
    }

    private func checkedLabel(_ data: TripFeed07Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(copy.updated + " " + copy.priceTime(data.observedAt), systemImage: "clock")
            if let stamp = data.itineraryObservedAt {
                Text(IumrahTripPanel.schedule.title(language) + " · " + copy.priceTime(stamp))
            }
        }.font(.footnote).foregroundStyle(.secondary)
    }

    private func routeButton(_ scope: TripFeed07Scope?, schedule: Bool) -> some View {
        Button {
            guard visible, scope == nil || selected == scope else { return }
            route(scope, schedule ? .schedule : .status, false)
            dismiss()
        } label: {
            Label(scope == nil ? copy.showTrips : schedule ? words.openSchedule : IumrahNavigationCopy.openTrip(language),
                  systemImage: schedule ? "calendar" : "suitcase")
        }
        .buttonStyle(IumrahSecondaryButtonStyle()).accessibilityIdentifier("iumrah.ai.companion.trip")
    }

    private var preferences: some View {
        Form {
            Section {
                Toggle(words.tips, isOn: memory.bind(\.enabled))
                    .accessibilityIdentifier("iumrah.ai.companion.optin")
                if memory.choice.enabled {
                    Toggle(words.statusTips, isOn: memory.bind(\.showStatus))
                    Toggle(words.scheduleTips, isOn: memory.bind(\.showSchedule))
                }
                if memory.choice.hasDismissals || (memory.choice.until ?? .distantPast) > now {
                    Button(words.resume) { memory.update { $0.resume() } }
                }
            } footer: { Text(words.permission) }
            Section {
                Picker(copy.departureAirport, selection: memory.bind(\.origin)) {
                    Text(copy.tripAny).tag("")
                    ForEach(AIJourneyQuery.origins, id: \.self) { code in Text(copy.journeyAirport(code)).tag(code) }
                }.accessibilityIdentifier("iumrah.ai.companion.origin")
                Toggle(copy.directOnly, isOn: memory.bind(\.direct)).accessibilityIdentifier("iumrah.ai.companion.nonstop")
                Picker(copy.tripCategory, selection: memory.bind(\.minimumStars)) {
                    Text(copy.tripAny).tag(0)
                    ForEach(3...5, id: \.self) { stars in Text("≥ " + String(stars) + " ★").tag(stars) }
                }
            } footer: { Text(words.remember) }
            Section {
                Button(words.reset, role: .destructive) { confirmation = true }
                    .disabled(memory.choice == .init())
                if memory.failed { Text(copy.error("storage")) }
            }
        }
        .confirmationDialog(words.reset, isPresented: $confirmation, titleVisibility: .visible) {
            Button(words.reset, role: .destructive) { once = false; onceScope = nil; careBuffer = .init(); memory.update { $0 = .init() } }
            Button(copy.cancelPlan, role: .cancel) {}
        }
        .navigationTitle(words.preferences).navigationBarTitleDisplayMode(.inline)
    }

    private var documents: some View {
        List {
            // Neither the imported guest proof nor a paired test reservation
            // authorizes opening passport files. No document identifier leaves Care.
            Text(words.noFiles).foregroundStyle(.secondary)
            if !consent { permission.listRowSeparator(.hidden) }
            else if let data = snapshot {
                summary(data)
                if !data.isFresh { Text(words.historyOnly).font(.footnote) }
                checkedLabel(data)
            }
            NavigationLink {
                Knowledge07Detail(language: language, topic: .documents)
            } label: { Label(words.guide, systemImage: "doc.text") }
            if let scope = selected {
                routeButton(scope, schedule: false).listRowSeparator(.hidden)
            }
        }.navigationTitle(IumrahNavigationCopy.documents(language))
    }

    @ViewBuilder private var care: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !consent { permission }
                else if refreshing { ProgressView(copy.recheck) }
                else if let scope = selected, let data = snapshot, data.isFresh, retained == nil || retained == scope {
                    CompanionCare07(scope: scope, data: data, day: day, copy: copy, words: words, buffer: $careBuffer)
                        .id(scope).privacySensitive()
                } else {
                    Text(selected == nil && !failed ? words.noTrip : words.checkFailed)
                    Button(copy.refresh) { request &+= 1 }.disabled(!online).frame(minHeight: 44)
                }
                Button {
                    guard visible else { return }
                    route(nil, .status, true)
                    dismiss()
                } label: { Label(copy.tripSupport, systemImage: "bubble.left.and.bubble.right") }
                    .buttonStyle(IumrahSecondaryButtonStyle())
            }.padding(20).frame(maxWidth: 560)
        }.navigationTitle(words.draft).navigationBarTitleDisplayMode(.inline)
    }
}
#endif
