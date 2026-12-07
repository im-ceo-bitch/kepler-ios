import NativeComposerKit
import SwiftUI
import UIKit

struct BookingChatView: View {
    private let directCarePhone = "+998508898845"
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var push = PushNotificationManager.shared
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore

    let requestedBookingID: String
    private var bookingID: String { bookings.careChatKey(for: requestedBookingID) }
    private var chatAvailable: Bool { bookings.canUseCareChat(for: requestedBookingID) }

    @StateObject private var appearance: CareChatAppearanceStore

    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var failedDraft: String?
    @State private var failedMessageID: String?
    @State private var pendingOutgoing: PendingOutgoingMessage?
    @State private var launchingOutgoing: PendingOutgoingMessage?
    @State private var isSending = false
    @State private var isSendingPhoto = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var composerAttachments: [ComposerAttachment] = []
    @State private var composerEpoch = UUID()
    @State private var failedPhotoID: UUID?
    @State private var registeredImmersive = false
    @State private var careProfile: IumrahPublicProfile?
    @State private var showCareProfile = false
    @State private var isAtBottom = true
    @State private var unseenIncomingCount = 0
    @State private var presentationByID: [String: CareMessagePresentation] = [:]
    @State private var composerFocused = false
    @State private var scrollViewportHeight: CGFloat = 0
    @Namespace private var sendNamespace

    private let bottomAnchorID = "care-chat-bottom-anchor"
    private let scrollCoordinateSpace = "care-chat-scroll-space"

    init(bookingID: String) {
        self.requestedBookingID = bookingID
        _appearance = StateObject(wrappedValue: CareChatAppearanceStore(bookingID: bookingID))
    }

    private var session: StoredBookingSession? { bookingID == "account" ? nil : bookings.booking(id: requestedBookingID) }

    var body: some View {
        Group {
            if chatAvailable { chatScreen }
            else { ContentUnavailableView(tr("Chat available after booking", "Чат доступен после бронирования", "Chat brondan keyin", "Чат брондан кейин"), systemImage: "lock.fill") }
        }
            .navigationDestination(isPresented: $showCareProfile) { careProfileScreen }
            .navigationBarBackButtonHidden(false)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .tint(.white)
            .statusBarHidden(false)
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .onAppear { if chatAvailable { chatDidAppear() } }
            .onChange(of: chatAvailable) { _, allowed in
                if !allowed { resetComposerScope(); messages = []; draft = ""; failedDraft = nil; pendingOutgoing = nil; launchingOutgoing = nil; composerFocused = false; errorMessage = nil; chatDidDisappear() }
                else { chatDidAppear() }
            }
            .onChange(of: bookingID) { _, newValue in
                resetComposerScope()
                messages = []; draft = ""; failedDraft = nil; pendingOutgoing = nil; launchingOutgoing = nil
                errorMessage = nil; composerFocused = false; isLoading = true
                if chatAvailable { push.activeChatBookingID = newValue }
            }
            .onDisappear(perform: chatDidDisappear)
    }

    private var careProfileScreen: some View {
        CareContactInfoView(
            appearance: appearance,
            profile: careProfile,
            language: settings.language,
            bookingNumber: session?.displayBookingNumber,
            onCall: openPhone,
            onTelegram: openTelegram,
            onWhatsApp: openWhatsApp,
            onClose: { showCareProfile = false }
        )
    }

    private var chatScreen: some View {
        ScrollViewReader { proxy in
            chatWithEvents(proxy: proxy)
        }
    }

    private func chatSurface(proxy: ScrollViewProxy) -> some View {
        NativeComposerHost(focused: composerFocused) {
            ZStack(alignment: .bottom) {
                CareConversationBackground(
                    wallpaper: appearance.wallpaper,
                    customImage: appearance.customImage,
                    motionEnabled: !showCareProfile
                )
                conversation(proxy: proxy)
            }
        } composer: {
            if !showCareProfile {
                VStack(spacing: 6) {
                    if let errorMessage { errorBar(errorMessage, proxy: proxy) }
                    composer(proxy: proxy)
                }
                .padding(.vertical, 6)
                .background(Color(uiColor: .systemBackground))
            }
        } bottomBar: {
            EmptyView()
        }
        .id(composerEpoch)
    }

    private func resetComposerScope() {
        composerEpoch = UUID()
        composerAttachments = []
        failedPhotoID = nil
        failedMessageID = nil
        isSending = false
        isSendingPhoto = false
        composerFocused = false
    }

    private func chatWithTasks(proxy: ScrollViewProxy) -> some View {
        chatSurface(proxy: proxy)
            .task(id: bookingID) { await synchronizeConversation(proxy: proxy) }
            .task { await prepareConversation() }
    }

    private func chatWithRefreshEvents(proxy: ScrollViewProxy) -> some View {
        chatWithTasks(proxy: proxy)
            .onChange(of: push.eventRevision) { _, _ in handlePushEvent(proxy: proxy) }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await load(silent: true, proxy: proxy) }
            }
            .onChange(of: bookings.chats[bookingID]) { _, value in
                messages = value ?? []
                rebuildMessagePresentation()
            }
            .onChange(of: messages) { _, _ in rebuildMessagePresentation() }
    }

    private func chatWithEvents(proxy: ScrollViewProxy) -> some View {
        chatWithRefreshEvents(proxy: proxy)
            .onChange(of: composerAttachments.map(\.id)) { _, ids in
                if let failedPhotoID, !ids.contains(failedPhotoID) {
                    self.failedPhotoID = nil
                    if failedDraft == nil { errorMessage = nil }
                }
            }
            .onChange(of: composerFocused) { _, focused in
                guard focused else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(120))
                    scrollToLatest(proxy)
                }
            }
            .toolbar {
                if !showCareProfile { chatToolbarContent }
            }
    }

    @MainActor
    private func synchronizeConversation(proxy: ScrollViewProxy) async {
        messages = bookings.cachedChat(for: bookingID)
        isLoading = messages.isEmpty
        rebuildMessagePresentation()
        await Task.yield()
        guard !Task.isCancelled else { return }
        scrollToLatest(proxy, animated: false)
        await load(proxy: proxy)
        await Task.yield()
        guard !Task.isCancelled else { return }
        scrollToLatest(proxy, animated: false)
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(15)) } catch { break }
            if scenePhase == .active { await load(silent: true, proxy: proxy) }
        }
    }

    @MainActor
    private func prepareConversation() async {
        await loadCareProfile()
        await PushNotificationManager.shared.ensureAuthorizationForBookedTrips(hasBookings: true)
        if let token = push.deviceToken {
            await bookings.syncPushSubscriptions(deviceToken: token, locale: settings.language.rawValue)
        }
    }

    private func handlePushEvent(proxy: ScrollViewProxy) {
        guard let event = push.lastEvent, bookings.careChatKey(for: event) == bookingID else { return }
        Task { await load(silent: true, proxy: proxy) }
    }

    private func chatDidAppear() {
        CareChatFeedback.shared.prepare()
        push.activeChatBookingID = bookingID
        guard !registeredImmersive else { return }
        registeredImmersive = true
        chrome.beginInternalNavigation()
    }

    private func chatDidDisappear() {
        if push.activeChatBookingID == bookingID { push.activeChatBookingID = nil }
        guard registeredImmersive else { return }
        registeredImmersive = false
        chrome.endInternalNavigation()
    }

    // MARK: - Conversation

    private func conversation(proxy: ScrollViewProxy) -> some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if isLoading && messages.isEmpty {
                        loadingState
                            .padding(.top, 88)
                    } else if messages.isEmpty && pendingOutgoing == nil {
                        emptyState
                            .padding(.top, 78)
                    } else {
                        messageHistory
                    }

                    if let pendingOutgoing {
                        pendingBubble(pendingOutgoing)
                            .id(pendingOutgoing.id)
                            .padding(.top, 4)
                            .transition(
                                .asymmetric(
                                    insertion: .move(edge: .bottom)
                                        .combined(with: .scale(scale: 0.94, anchor: .bottomTrailing))
                                        .combined(with: .opacity),
                                    removal: .opacity
                                )
                            )
                    }

                    GeometryReader { geometry in
                        Color.clear
                            .preference(
                                key: CareChatBottomYPreferenceKey.self,
                                value: geometry.frame(in: .named(scrollCoordinateSpace)).maxY
                            )
                    }
                    .frame(height: 2)
                    .id(bottomAnchorID)
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity)
                .frame(minHeight: max(scrollViewportHeight - 32, 0), alignment: .bottom)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .contentMargins(.bottom, 4, for: .scrollContent)
            .coordinateSpace(name: scrollCoordinateSpace)
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { scrollViewportHeight = geometry.size.height }
                        .onChange(of: geometry.size.height) { _, newValue in
                            scrollViewportHeight = newValue
                        }
                }
            }
            .onPreferenceChange(CareChatBottomYPreferenceKey.self) { bottomY in
                guard scrollViewportHeight > 0 else { return }
                let nearBottom = bottomY <= scrollViewportHeight + 84
                if nearBottom != isAtBottom {
                    withAnimation(.easeOut(duration: 0.16)) {
                        isAtBottom = nearBottom
                    }
                }
                if nearBottom {
                    unseenIncomingCount = 0
                }
            }

            if !isAtBottom && (!messages.isEmpty || pendingOutgoing != nil) {
                Button {
                    if appearance.hapticsEnabled { IumrahHaptics.selection() }
                    unseenIncomingCount = 0
                    scrollToLatest(proxy)
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 17, weight: .bold))
                            .frame(width: 40, height: 40)

                        if unseenIncomingCount > 0 {
                            Text("\(min(unseenIncomingCount, 99))")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(minWidth: 20, minHeight: 20)
                                .background(outgoingAccentColor, in: Capsule())
                                .offset(x: 7, y: -6)
                        }
                    }
                    .foregroundStyle(conversationPrimary)
                }
                .careNativeGlassButton()
                .padding(.trailing, 16)
                .padding(.bottom, 14)
                .transition(.scale(scale: 0.86).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private var messageHistory: some View {
        ForEach(messages) { message in
            let meta = presentationByID[message.id] ?? fallbackPresentation(for: message)

            if meta.showDateSeparator {
                dateSeparator(meta.dateSeparatorText)
                    .padding(.vertical, meta.isFirst ? 10 : 16)
            }

            CareChatMessageRow(
                message: message,
                bookingID: bookingID,
                language: settings.language,
                isMine: meta.isMine,
                groupStart: meta.groupStart,
                groupEnd: meta.groupEnd,
                showDelivery: meta.showDelivery,
                wallpaperActive: appearance.wallpaper.isVisual,
                timestampText: meta.timeText
            )
            .id(message.id)
            .padding(.bottom, meta.groupEnd ? 8 : 2)
            .transition(
                .asymmetric(
                    insertion: .move(edge: .bottom)
                        .combined(with: .scale(scale: 0.96, anchor: meta.isMine ? .bottomTrailing : .bottomLeading))
                        .combined(with: .opacity),
                    removal: .opacity
                )
            )
        }
    }

    private var loadingState: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.regular)
                .tint(conversationSecondary)
            Text(L10n.text("chat_load", settings.language))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(conversationSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            CareProfileAvatar(profile: careProfile, size: 92)
                .shadow(color: .black.opacity(0.12), radius: 18, y: 8)

            VStack(spacing: 7) {
                Text(L10n.text("chat_empty_title", settings.language))
                    .font(.system(size: 28, weight: .bold, design: .default))
                    .foregroundStyle(conversationPrimary)
                    .multilineTextAlignment(.center)

                Text(L10n.text("chat_empty_body", settings.language))
                    .font(.system(size: 17))
                    .foregroundStyle(conversationSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 26)
            }

            HStack(spacing: 8) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text(careSupportText)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(2)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(Color.black.opacity(0.82), in: Capsule())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    private func dateSeparator(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(conversationSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                if appearance.wallpaper.isVisual {
                    Capsule()
                        .fill(Color.clear)
                        .iumrahGlass(in: Capsule())
                }
            }
            .frame(maxWidth: .infinity)
    }

    private func pendingBubble(_ pending: PendingOutgoingMessage) -> some View {
        HStack(alignment: .bottom) {
            Spacer(minLength: 42)

            VStack(alignment: .trailing, spacing: 0) {
                VStack(alignment: .trailing, spacing: 5) {
                    Text(pending.body)
                        .font(.system(size: 16.5))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 5) {
                        Text(messageTimeLabel(pending.createdAt))
                            .font(.system(size: 10.5, weight: .medium, design: .default))
                            .monospacedDigit()
                        ProgressView()
                            .controlSize(.mini)
                            .tint(composerControlColor)
                            .tint(.white.opacity(0.76))
                    }
                    .foregroundStyle(.white.opacity(0.72))
                }
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .background {
                    CareMessageBubbleShape(isMine: true, groupStart: true, groupEnd: true)
                        .fill(outgoingAccentColor.opacity(0.98))
                }
            }
            .matchedGeometryEffect(id: "care-send-\(pending.id)", in: sendNamespace, isSource: false)
        }
    }

    // MARK: - Native Navigation Toolbar

    @ToolbarContentBuilder
    private var chatToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Button {
                if appearance.hapticsEnabled { IumrahHaptics.selection() }
                composerFocused = false
                withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) {
                    showCareProfile = true
                }
            } label: {
                HStack(spacing: 8) {
                    CareProfileAvatar(profile: careProfile, size: 30)
                        .shadow(
                            color: .black.opacity(appearance.wallpaper.isVisual ? 0.18 : 0.07),
                            radius: 4,
                            y: 2
                        )

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Text("iumrah Care")
                                .font(.system(size: 16, weight: .semibold))
                                .lineLimit(1)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 7.5, weight: .bold))
                        }
                        Text(tr("Support", "Поддержка", "Yordam", "Ёрдам"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(headerPrimary.opacity(0.62))
                    }
                }
                .foregroundStyle(headerPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr(
                "Open iumrah Care information",
                "Открыть информацию iumrah Care",
                "iumrah Care ma’lumotini ochish",
                "iumrah Care маълумотини очиш"
            ))
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                if appearance.hapticsEnabled { IumrahHaptics.selection() }
                composerFocused = false
                withAnimation(.spring(response: 0.42, dampingFraction: 0.92)) {
                    showCareProfile = true
                }
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
            }
            .accessibilityLabel(tr(
                "Care information",
                "Информация iumrah Care",
                "iumrah Care ma’lumoti",
                "iumrah Care маълумоти"
            ))
        }
    }

    // MARK: - Composer

    private var nativeComposerConfiguration: ComposerConfiguration {
        var config = ComposerConfiguration()
        config.placeholder = L10n.text("chat_placeholder", settings.language)
        config.modelPrefix = ""
        config.showModel = false
        config.showPlugins = false
        config.showFiles = false
        config.showCamera = false
        config.showMicrophone = false
        config.showPhotos = true
        config.useLiquidGlass = true
        config.clearOnSend = false
        config.dismissKeyboardOnSend = false
        config.haptics = appearance.hapticsEnabled
        config.importLimits = ComposerImportLimits(maxCount: 1, maxItemBytes: 25 * 1024 * 1024, maxTotalBytes: 25 * 1024 * 1024)
        config.photoTitle = composerLabel("Photos", "Фото", "Rasmlar", "Расмлар", "Fotoğraflar", "الصور", "Foto", "Foto")
        config.sendTitle = composerLabel("Send", "Отправить", "Yuborish", "Юбориш", "Gönder", "إرسال", "Kirim", "Hantar")
        config.closeTitle = composerLabel("Close", "Закрыть", "Yopish", "Ёпиш", "Kapat", "إغلاق", "Tutup", "Tutup")
        config.attachmentTitle = composerLabel("Attachments", "Вложения", "Biriktirmalar", "Бириктирмалар", "Ekler", "المرفقات", "Lampiran", "Lampiran")
        return config
    }

    private func composerLabel(_ en: String, _ ru: String, _ uz: String, _ cy: String, _ tr: String, _ ar: String, _ id: String, _ ms: String) -> String {
        switch settings.language {
        case .english: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        case .turkish: return tr
        case .arabic: return ar
        case .indonesian: return id
        case .malay: return ms
        }
    }

    private func composer(proxy: ScrollViewProxy) -> some View {
        NativeComposer(
            text: $draft,
            attachments: $composerAttachments,
            model: .constant(0),
            focused: $composerFocused,
            models: [],
            configuration: nativeComposerConfiguration,
            onSend: { submission in
                let epoch = composerEpoch
                let scope = bookingID
                Task { await submitComposer(submission, scope: scope, epoch: epoch, proxy: proxy) }
            },
            canSubmit: { _ in chatAvailable && !isSending && !isSendingPhoto }
        )
        .tint(.primary)
        .foregroundStyle(Color.primary)
        .disabled(isSending || isSendingPhoto)
        .accessibilityIdentifier("iumrah.care.nativeComposer")
        .overlay(alignment: .bottomTrailing) {
            if let launchingOutgoing {
                Text(launchingOutgoing.body)
                    .font(.system(size: 17))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .background {
                        CareMessageBubbleShape(isMine: true, groupStart: true, groupEnd: true)
                            .fill(outgoingAccentColor)
                    }
                    .matchedGeometryEffect(id: "care-send-\(launchingOutgoing.id)", in: sendNamespace, isSource: true)
                    .padding(.trailing, 12)
                    .padding(.bottom, 1)
                    .allowsHitTesting(false)
                    .zIndex(5)
            }
        }
    }

    private var outgoingAccentColor: Color {
        colorScheme == .dark ? Color(white: 0.24) : .black
    }

    private var composerControlColor: Color {
        .primary
    }

    // MARK: - Error

    private func errorBar(_ message: String, proxy: ScrollViewProxy) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)

            Text(message)
                .font(.system(size: 13.5))
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button(L10n.text("chat_retry", settings.language)) {
                guard !isSending && !isSendingPhoto else { return }
                if failedDraft != nil || (failedPhotoID != nil && composerAttachments.contains(where: { $0.id == failedPhotoID })) {
                    let epoch = composerEpoch
                    let scope = bookingID
                    let submission = ComposerSubmission(text: draft, attachments: composerAttachments, model: 0)
                    Task { await submitComposer(submission, scope: scope, epoch: epoch, proxy: proxy) }
                } else {
                    Task { await load(proxy: proxy) }
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.primary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.iumrahCardBackground)
    }

    // MARK: - Loading / Sending

    @MainActor
    private func load(silent: Bool = false, proxy: ScrollViewProxy? = nil) async {
        if !silent && messages.isEmpty { isLoading = true }
        defer { if !silent { isLoading = false } }

        do {
            let previousIDs = Set(messages.map(\.id))
            let scope = bookingID
            let loaded = try await bookings.loadChat(for: scope)
            guard !Task.isCancelled, scope == bookingID, chatAvailable else { return }

            let newIncoming = loaded.filter { message in
                !previousIDs.contains(message.id) && !isMine(message)
            }

            if loaded != messages {
                messages = loaded
            }

            if failedDraft == nil && failedPhotoID == nil { errorMessage = nil }

            guard silent, !newIncoming.isEmpty else { return }

            if appearance.soundsEnabled {
                CareChatFeedback.shared.play(.receive)
            }
            if appearance.hapticsEnabled {
                IumrahHaptics.soft()
            }

            if isAtBottom, let proxy {
                scrollToLatest(proxy)
            } else {
                unseenIncomingCount += newIncoming.count
            }
        } catch {
            if !silent && !(error is CancellationError) { errorMessage = chatErrorMessage(error) }
        }
    }

    @MainActor
    private func submitComposer(_ submission: ComposerSubmission, scope: String, epoch: UUID, proxy: ScrollViewProxy) async {
        guard composerScopeIsCurrent(scope, epoch), !isSending, !isSendingPhoto else { return }
        let message = submission.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty || !submission.attachments.isEmpty else { return }
        isSending = true
        defer { if composerEpoch == epoch { isSending = false; isSendingPhoto = false } }
        errorMessage = nil
        if !message.isEmpty {
            guard await sendText(message, originalDraft: submission.text, scope: scope, epoch: epoch, proxy: proxy) else { return }
        }
        for attachment in submission.attachments {
            guard composerScopeIsCurrent(scope, epoch) else { return }
            guard await sendPhoto(attachment, scope: scope, epoch: epoch, proxy: proxy) else { return }
        }
    }

    private func composerScopeIsCurrent(_ scope: String, _ epoch: UUID) -> Bool {
        chatAvailable && bookingID == scope && composerEpoch == epoch
    }

    @MainActor
    private func sendText(_ message: String, originalDraft: String, scope: String, epoch: UUID, proxy: ScrollViewProxy) async -> Bool {
        let requestID = failedDraft == message ? (failedMessageID ?? UUID().uuidString) : UUID().uuidString
        failedDraft = nil
        failedMessageID = nil
        let pending = PendingOutgoingMessage(id: requestID, body: message, createdAt: Date())
        launchingOutgoing = pending
        // Keep the draft until the existing server/store accepts it.
        await Task.yield()
        guard composerScopeIsCurrent(scope, epoch) else { return false }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            pendingOutgoing = pending
            launchingOutgoing = nil
        }
        scrollToLatest(proxy)
        do {
            _ = try await bookings.send(message: message, for: scope, clientMessageID: requestID)
            guard composerScopeIsCurrent(scope, epoch) else { return false }
            var transaction = Transaction()
            transaction.animation = nil
            withTransaction(transaction) {
                messages = (bookings.chats[scope] ?? messages).sorted(by: { $0.createdAt < $1.createdAt })
                pendingOutgoing = nil
                launchingOutgoing = nil
                if draft == originalDraft { draft = "" }
            }
            if appearance.soundsEnabled { CareChatFeedback.shared.play(.send) }
            if appearance.hapticsEnabled { IumrahHaptics.selection() }
            scrollToLatest(proxy)
            return true
        } catch {
            guard composerScopeIsCurrent(scope, epoch) else { return false }
            withAnimation(.easeOut(duration: 0.16)) {
                pendingOutgoing = nil
                launchingOutgoing = nil
            }
            failedDraft = message
            failedMessageID = requestID
            errorMessage = L10n.format("chat_send_failed", settings.language, chatErrorMessage(error))
            if appearance.soundsEnabled { CareChatFeedback.shared.play(.error) }
            if appearance.hapticsEnabled { IumrahHaptics.error() }
            return false
        }
    }

    @MainActor
    private func sendPhoto(_ attachment: ComposerAttachment, scope: String, epoch: UUID, proxy: ScrollViewProxy) async -> Bool {
        isSendingPhoto = true
        defer { if composerEpoch == epoch { isSendingPhoto = false } }
        do {
            guard let data = optimizedChatJPEG(attachment.data) else { throw APIError.invalidResponse }
            guard composerScopeIsCurrent(scope, epoch) else { return false }
            _ = try await bookings.sendPhoto(data: data, for: scope)
            guard composerScopeIsCurrent(scope, epoch) else { return false }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.88)) {
                messages = (bookings.chats[scope] ?? messages).sorted(by: { $0.createdAt < $1.createdAt })
                composerAttachments.removeAll { $0.id == attachment.id }
            }
            failedPhotoID = nil
            if appearance.soundsEnabled { CareChatFeedback.shared.play(.send) }
            if appearance.hapticsEnabled { IumrahHaptics.selection() }
            scrollToLatest(proxy)
            return true
        } catch {
            guard composerScopeIsCurrent(scope, epoch) else { return false }
            failedPhotoID = attachment.id
            errorMessage = L10n.format("chat_send_failed", settings.language, chatErrorMessage(error))
            if appearance.soundsEnabled { CareChatFeedback.shared.play(.error) }
            if appearance.hapticsEnabled { IumrahHaptics.error() }
            return false
        }
    }

    private func chatErrorMessage(_ error: Error) -> String {
        if isAuthorizationError(error) {
            return tr(
                "Your booking session needs to be refreshed. Return to the booking once, then open Care again.",
                "Сессия бронирования требует обновления. Вернитесь в бронь и откройте Care снова.",
                "Bron sessiyasini yangilash kerak. Bronga qayting va Care’ni yana oching.",
                "Брон сессиясини янгилаш керак. Бронга қайтинг ва Care’ни яна очинг."
            )
        }
        return L10n.error(error, settings.language)
    }

    private func isAuthorizationError(_ error: Error) -> Bool {
        switch error {
        case APIError.status(let code):
            return code == 401 || code == 403
        case APIError.server(let code, let message):
            let normalized = message.uppercased()
            return code == 401 || code == 403 || normalized.contains("UNAUTHORIZED") || normalized.contains("TOKEN_EXPIRED")
        default:
            return false
        }
    }

    // MARK: - Message Grouping / Dates

    private func isMine(_ message: ChatMessage) -> Bool {
        ["client", "pilgrim"].contains(message.senderType.lowercased())
    }

    private func isGroupStart(at index: Int) -> Bool {
        guard index > 0 else { return true }
        let current = messages[index]
        let previous = messages[index - 1]
        guard isMine(current) == isMine(previous) else { return true }
        guard let currentDate = parsedDate(current.createdAt), let previousDate = parsedDate(previous.createdAt) else { return true }
        return currentDate.timeIntervalSince(previousDate) > 120 || shouldShowDateSeparator(at: index)
    }

    private func isGroupEnd(at index: Int) -> Bool {
        guard index < messages.count - 1 else { return true }
        let current = messages[index]
        let next = messages[index + 1]
        guard isMine(current) == isMine(next) else { return true }
        guard let currentDate = parsedDate(current.createdAt), let nextDate = parsedDate(next.createdAt) else { return true }
        return nextDate.timeIntervalSince(currentDate) > 120 || shouldShowDateSeparator(at: index + 1)
    }

    private func rowBottomSpacing(at index: Int) -> CGFloat {
        isGroupEnd(at: index) ? 8 : 2
    }

    private func shouldShowDelivery(for index: Int) -> Bool {
        isMine(messages[index])
    }

    private func shouldShowDateSeparator(at index: Int) -> Bool {
        guard index > 0 else { return true }
        guard let current = parsedDate(messages[index].createdAt),
              let previous = parsedDate(messages[index - 1].createdAt) else { return false }

        return !Calendar.current.isDate(current, inSameDayAs: previous)
    }

    private func dateSeparatorLabel(_ raw: String) -> String {
        guard let date = parsedDate(raw) else { return "" }
        let calendar = Calendar.current

        if calendar.isDateInToday(date) {
            return tr("Today", "Сегодня", "Bugun", "Бугун")
        }

        if calendar.isDateInYesterday(date) {
            return tr("Yesterday", "Вчера", "Kecha", "Кеча")
        }

        let output = DateFormatter()
        output.locale = Locale(identifier: settings.language.localeIdentifier)
        output.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return output.string(from: date)
    }

    private func messageTimeLabel(_ raw: String) -> String {
        guard let date = parsedDate(raw) else { return "" }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private func messageTimeLabel(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private func rebuildMessagePresentation() {
        guard !messages.isEmpty else {
            presentationByID = [:]
            return
        }

        var next: [String: CareMessagePresentation] = [:]
        next.reserveCapacity(messages.count)

        for index in messages.indices {
            let message = messages[index]
            let showDate = shouldShowDateSeparator(at: index)
            next[message.id] = CareMessagePresentation(
                isMine: isMine(message),
                groupStart: isGroupStart(at: index),
                groupEnd: isGroupEnd(at: index),
                showDelivery: shouldShowDelivery(for: index),
                showDateSeparator: showDate,
                dateSeparatorText: showDate ? dateSeparatorLabel(message.createdAt) : "",
                timeText: messageTimeLabel(message.createdAt),
                isFirst: index == messages.startIndex
            )
        }

        presentationByID = next
    }

    private func fallbackPresentation(for message: ChatMessage) -> CareMessagePresentation {
        CareMessagePresentation(
            isMine: isMine(message),
            groupStart: true,
            groupEnd: true,
            showDelivery: false,
            showDateSeparator: false,
            dateSeparatorText: "",
            timeText: messageTimeLabel(message.createdAt),
            isFirst: false
        )
    }

    private func parsedDate(_ raw: String) -> Date? {
        ISO8601DateFormatter.chatDefault.date(from: raw) ?? ISO8601DateFormatter.chatFractional.date(from: raw)
    }

    private func scrollToLatest(_ proxy: ScrollViewProxy, animated: Bool = true) {
        if animated {
            withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.90)) {
                proxy.scrollTo(bottomAnchorID, anchor: .bottom)
            }
        } else {
            proxy.scrollTo(bottomAnchorID, anchor: .bottom)
        }
    }

    // MARK: - Care Profile Actions

    @MainActor
    private func loadCareProfile() async {
        guard careProfile == nil else { return }
        careProfile = try? await ChatService().loadCareProfile()
    }

    private var preferredPhone: String {
        directCarePhone
    }

    private func openPhone() {
        let digits = preferredPhone.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty, let url = URL(string: "tel:\(digits)") else { return }
        UIApplication.shared.open(url)
    }

    private func openTelegram() {
        guard let raw = careProfile?.telegram.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return }
        let url: URL?
        if raw.lowercased().hasPrefix("http") {
            url = URL(string: raw)
        } else {
            let username = raw
                .replacingOccurrences(of: "@", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            url = URL(string: "https://t.me/\(username)")
        }
        if let url { UIApplication.shared.open(url) }
    }

    private func openWhatsApp() {
        guard let raw = careProfile?.whatsapp.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return }
        if raw.lowercased().hasPrefix("http"), let url = URL(string: raw) {
            UIApplication.shared.open(url)
            return
        }
        let digits = raw.filter(\.isNumber)
        guard !digits.isEmpty, let url = URL(string: "https://wa.me/\(digits)") else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Presentation Helpers

    private var careSupportText: String {
        tr(
            "Support by your side throughout your journey",
            "Поддержка рядом на всех этапах вашей поездки",
            "Safaringizning barcha bosqichlarida yoningizdagi yordam",
            "Сафарингизнинг барча босқичларида ёнингиздаги ёрдам"
        )
    }

    private var conversationPrimary: Color {
        appearance.wallpaper.isVisual ? .white : .primary
    }

    private var conversationSecondary: Color {
        appearance.wallpaper.isVisual ? .white.opacity(0.92) : .secondary
    }

    private var headerPrimary: Color { .white }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language {
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}

private struct CareMessagePresentation {
    let isMine: Bool
    let groupStart: Bool
    let groupEnd: Bool
    let showDelivery: Bool
    let showDateSeparator: Bool
    let dateSeparatorText: String
    let timeText: String
    let isFirst: Bool
}

private struct CareChatBottomYPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct PendingOutgoingMessage: Identifiable, Equatable {
    let id: String
    let body: String
    let createdAt: Date
}

private func optimizedChatJPEG(_ data: Data) -> Data? {
    guard let image = UIImage(data: data) else { return nil }
    let maxSide: CGFloat = 1600
    let sourceSize = image.size
    let largest = max(sourceSize.width, sourceSize.height)
    let scale = largest > maxSide ? maxSide / largest : 1
    let target = CGSize(
        width: max(1, sourceSize.width * scale),
        height: max(1, sourceSize.height * scale)
    )
    let renderer = UIGraphicsImageRenderer(size: target)
    let normalized = renderer.image { _ in
        image.draw(in: CGRect(origin: .zero, size: target))
    }
    return normalized.jpegData(compressionQuality: 0.80)
}

private extension ISO8601DateFormatter {
    static let chatDefault: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static let chatFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}
