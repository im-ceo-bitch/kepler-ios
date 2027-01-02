import SwiftUI

extension IumrahCareContacts {
    static let shared = IumrahCareContacts(supportPhone: IumrahQuickActionCenter.shared.supportPhoneNumber) { refresh in
        let directory = IumrahHomeTeamDirectory.shared
        await directory.load(refresh: refresh)
        guard directory.phase == .ready else { return nil }
        // Public profiles may have redacted channels. Never pick an arbitrary
        // guide's number as the official support line.
        let owner = directory.publicProfiles.first(where: { $0.isOwner })
        return Channels(phone: owner?.phoneUZ ?? "", telegram: owner?.telegram ?? "", whatsApp: owner?.whatsapp ?? "")
    }
}

struct CareHomeView: View {
    @Environment(\.iumrahTabIsActive) private var activeTab
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore

    #if IUMRAH_AI_PILOT
    @Environment(\.iumrahRootNavigationSuppressed) private var aiSuppressed
    @State private var aiCareID05: String?
    private var aiCareRequest05: UUID? {
        guard activeTab, !observer, !aiSuppressed, chrome.currentTab == .care,
              bookings.aiVisibleScope05(account) != nil, bookings.aiNavigation05?.care == true else { return nil }
        return bookings.aiNavigation05?.nonce
    }
    @State private var showTeam = false

    private var staffAction: (() -> Void)? {
        guard let key = chatKey(for: trip) else { return nil }
        return {
            guard activeTab, !observer, !aiSuppressed, key == chatKey(for: trip) else { return }
            inquiry = ""
            openedChatBookingID = key
        }
    }

    @ViewBuilder private var supportRoot: some View {
        if !observer && !aiSuppressed {
            let storage = IumrahAIStorage(account: account.iumrahID, session: account.bearerToken)
            IumrahAIPage(storage: storage, openTeam: { showTeam = true }, openStaffChat: staffAction)
                .id(storage.scope)
                .navigationDestination(isPresented: $showTeam) { teamPage }
        } else {
            teamPage
        }
    }

    private func dismissPilotDestinations() {
        showTeam = false
        aiCareID05 = nil
    }
    #endif
    @State private var showDiscoveryCareRequest = false
    @State private var openedChatBookingID: String?
    @State private var inquiry = ""
    @State private var failedLink: String?
    @State private var spotlight: CareTarget?
    @AccessibilityFocusState private var focusedTarget: CareTarget?

    private var contacts: IumrahCareContacts { .shared }
    private var copy: CareCopy { CareCopy(language: settings.language) }

    private var trip: StoredBookingSession? {
        let token = account.bearerToken
        guard !observer, let id = bookings.journeySnapshot(accountToken: token)?.operationalBookingID else { return nil }
        return bookings.journeySessions(accountToken: token).first {
            $0.id == id && $0.journeyCandidate.status.isActive
        }
    }

    private func chatKey(for session: StoredBookingSession?) -> String? {
        guard let session, bookings.canUseCareChat(for: session.id) else { return nil }
        return bookings.careChatKey(for: session.id)
    }

    private var requestedChatRevision: Int? {
        guard activeTab, !observer, chrome.currentTab == .care,
              let snapshot = bookings.journeySnapshot(accountToken: account.bearerToken), !snapshot.presentation.isPreview,
              let id = chrome.requestedChatBookingID, bookings.canUseCareChat(for: id) else { return nil }
        return chrome.chatRouteRevision
    }

    private var chatAccessRevoked: Bool {
        guard let key = openedChatBookingID else { return false }
        return !bookings.canUseCareChat(for: key)
    }

    private var teamPage: some View {
        let session = trip
        let key = chatKey(for: session)
        let targets = CareTarget.anchors(hasChat: key != nil, hasTrip: session != nil,
                                         hasPhone: contacts.phoneURL != nil, hasTelegram: contacts.telegramURL != nil)
        ScrollViewReader { proxy in
            IumrahNativeTabPage(.support, onRefresh: { await refreshCare() },
                                helpContext: key == nil ? "support.no_booking" : "support.active",
                                header: { careActions(targets, proxy: proxy) }) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
                    #if IUMRAH_AI_PILOT
                    if !observer && !aiSuppressed && !showDiscoveryCareRequest {
                        IumrahAITravelAdvice()
                    }
                    #endif
                    careHero(key: key)
                        .accessibilityIdentifier("iumrah.care.team.hero")
                    if let session {
                        team(session, key: key)
                    }
                    CareEmergencyCard(copy: copy, open: open)
                        .modifier(CareHighlight(active: spotlight == .emergency))
                        .accessibilityFocused($focusedTarget, equals: .emergency)
                        .id(CareTarget.emergency)
                    CareHelpCard(copy: copy, session: session, openFamily: {
                        if let session { chrome.openBooking(id: session.id, panel: .lovedOnes) }
                    })
                    .modifier(CareHighlight(active: spotlight == .help))
                    .accessibilityFocused($focusedTarget, equals: .help)
                    .id(CareTarget.help)
                    #if IUMRAH_AI_PILOT
                    if !observer && !aiSuppressed { IumrahAIPilotTripImport() }
                    #endif
                }
                .frame(maxWidth: 600)
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.bottom, IumrahFoundation.Space.section)
                .frame(maxWidth: .infinity)
            }
        }
    }

    var body: some View {
        Group {
            #if IUMRAH_AI_PILOT
            supportRoot
            #else
            teamPage
            #endif
        }
        #if IUMRAH_AI_PILOT
        .onChange(of: aiCareRequest05, initial: true) { _, nonce in
            guard nonce != nil, requestedChatRevision == nil, openedChatBookingID == nil,
                  let route = bookings.takeAITripNavigation05(care: true) else { return }
            showTeam = route.id == nil
            showDiscoveryCareRequest = false
            aiCareID05 = route.id
        }
        .navigationDestination(item: $aiCareID05) { id in
            AITripDetail05(id: id, care: true).id(id)
        }
        .onChange(of: observer || aiSuppressed) { _, hide in
            if hide { dismissPilotDestinations() }
        }
        .onChange(of: account.bearerToken) { _, _ in dismissPilotDestinations() }
        #endif
        .navigationDestination(isPresented: $showDiscoveryCareRequest) {
            IumrahCareRequestView().toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(item: $openedChatBookingID) { key in
            if bookings.canUseCareChat(for: key) {
                BookingChatView(bookingID: key, initialDraft: inquiry).id(key).toolbar(.hidden, for: .tabBar)
            }
        }
        .onChange(of: account.iumrahID) { _, _ in
            showDiscoveryCareRequest = false
            #if IUMRAH_AI_PILOT
            dismissPilotDestinations()
            #endif
            closeChat()
        }
        .onChange(of: chatAccessRevoked) { _, revoked in
            if revoked { closeChat() }
        }
        .onChange(of: requestedChatRevision, initial: true) { _, revision in
            guard revision != nil, let id = chrome.requestedChatBookingID, bookings.canUseCareChat(for: id) else { return }
            #if IUMRAH_AI_PILOT
            dismissPilotDestinations()
            // An explicit staff notification takes priority over an older AI shortcut.
            _ = bookings.takeAITripNavigation05(care: true)
            #endif
            chrome.requestedChatBookingID = nil
            showDiscoveryCareRequest = false
            inquiry = ""
            openedChatBookingID = bookings.careChatKey(for: id)
        }
        .task(id: activeTab) {
            guard activeTab else { return }
            await contacts.load()
        }
        .task(id: spotlight) {
            guard spotlight != nil else { return }
            do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
            withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.press) { spotlight = nil }
        }
        .alert(copy.unavailable, isPresented: Binding(get: { failedLink != nil }, set: { if !$0 { failedLink = nil } })) {
            Button("OK", role: .cancel) { failedLink = nil }
        } message: { Text(verbatim: failedLink ?? "") }
    }

    private func careActions(_ targets: [CareTarget], proxy: ScrollViewProxy) -> some View {
        IumrahHeaderPills(labels: targets.map(copy.label), symbols: targets.map(\.symbol)) { index in
            guard targets.indices.contains(index) else { return }
            let target = targets[index]
            let anchor: UnitPoint
            switch target {
            case .phone, .chat, .telegram, .consultant: anchor = .center
            default: anchor = .top
            }
            // No navigation, network request or external call from a capsule.
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.34)) {
                proxy.scrollTo(target, anchor: anchor)
                spotlight = target
            }
            focusedTarget = target
        }
    }

    private func careHero(key: String?) -> some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(1.75, contentMode: .fit)
                .overlay {
                    Image("IumrahCareTeamHero").resizable().scaledToFill().accessibilityHidden(true)
                }
                .clipped()
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                    Text("iumrah Care").font(IumrahType.sectionTitle).accessibilityAddTraits(.isHeader)
                    Text(copy.careDescription).font(.subheadline).foregroundStyle(.secondary)
                }
                if let key {
                    Button(copy.openChat) {
                        guard key == chatKey(for: trip) else { return }
                        inquiry = ""
                        openedChatBookingID = key
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityFocused($focusedTarget, equals: .chat)
                    .modifier(CareHighlight(active: spotlight == .chat, pill: true))
                    .id(CareTarget.chat)
                } else {
                    requestButton(primary: true)
                }
                CareEqualLayout(inlineWhenPossible: true) {
                    if let phone = contacts.phoneURL {
                        channel(.phone, url: phone)
                    }
                    if let telegram = contacts.telegramURL {
                        channel(.telegram, url: telegram)
                    }
                }
                if key != nil { requestButton(primary: false) }
                if contacts.failed {
                    Button {
                        Task { await contacts.load(refresh: true) }
                    } label: {
                        Label(copy.reload, systemImage: "arrow.clockwise").font(.subheadline)
                            .frame(maxWidth: .infinity, minHeight: IumrahFoundation.Size.minimumTapTarget)
                    }
                }
            }
            .padding(IumrahDesign.cardPadding)
        }
        .iumrahSurface()
    }

    private func channel(_ target: CareTarget, url: URL) -> some View {
        Button { open(url) } label: { Label(copy.label(target), systemImage: target.symbol) }
            .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
            .accessibilityFocused($focusedTarget, equals: target)
            .modifier(CareHighlight(active: spotlight == target, pill: true))
            .id(target)
    }

    private func requestButton(primary: Bool) -> some View {
        Button(primary ? copy.request : copy.label(.consultant)) { showDiscoveryCareRequest = true }
            .buttonStyle(IumrahActionButtonStyle(appearance: primary ? .primary : .tertiary, compact: !primary))
            .accessibilityFocused($focusedTarget, equals: .consultant)
            .modifier(CareHighlight(active: spotlight == .consultant, pill: true))
            .id(CareTarget.consultant)
    }

    private func team(_ session: StoredBookingSession, key: String?) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahFoundationSectionTitle(title: copy.team,
                subtitle: session.displayBookingNumber == "#----" ? nil : session.displayBookingNumber)
            CareEqualLayout {
                ForEach([CareTarget.guide, .driver, .agency], id: \.self) { role in
                    CareTeamCard(role: role, session: session, copy: copy, open: open,
                                 chatAvailable: key != nil,
                                 ask: { askCare(role, for: session.id, key: key) })
                        .modifier(CareHighlight(active: spotlight == role))
                        .accessibilityFocused($focusedTarget, equals: role)
                        .id(role)
                }
            }
        }
    }

    private func askCare(_ role: CareTarget, for id: String, key: String?) {
        guard let session = trip, session.id == id, chatKey(for: session) == key else { return }
        guard let key else {
            if let phone = contacts.phoneURL { open(phone) }
            return
        }
        let number = session.displayBookingNumber
        inquiry = (number == "#----" ? "" : number + " · ") + copy.inquiry(role)
        openedChatBookingID = key
    }

    private func open(_ url: URL) {
        openURL(url) { accepted in
            if !accepted {
                failedLink = url.scheme == "tel" ? String(url.absoluteString.dropFirst(4)) : url.absoluteString
            }
        }
    }

    private func closeChat() {
        openedChatBookingID = nil
        inquiry = ""
    }

    @MainActor
    private func refreshCare() async {
        async let directory: Void = contacts.load(refresh: true)
        if !observer && (bookings.hasCareAccount || !bookings.journeyScopedSessions.isEmpty) {
            await bookings.refreshJourneyStatuses(restoringAccount: true)
        }
        await directory
    }
}
