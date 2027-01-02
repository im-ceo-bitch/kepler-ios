import SwiftUI

/// The two observer roots are independent of the user's own bookings. Entering
/// either one must not start any location services or ask for an account.
struct FamilyObserverLanding: View {
    @EnvironmentObject private var family: FamilyAccessStore
    let openInvitation: () -> Void

    var body: some View {
        FamilyObserverPage(openInvitation: openInvitation)
            .refreshable { await family.refresh() }
    }
}

struct FamilyObserverLocator: View {
    let openInvitation: () -> Void

    var body: some View {
        FamilyLocatorView(openInvitation: openInvitation)
    }
}

private struct FamilyObserverPage: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahNavigationChromeStyle) private var chromeStyle
    @EnvironmentObject private var home: FamilyHomeRoutes
    @Environment(\.familyHomeSnapshot) private var snapshot
    @ObservedObject private var alerts = FamilyHomeAlerts.shared
    @ObservedObject private var notifications = ClientNotificationCenter.shared
    let openInvitation: () -> Void

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var unread: Int { notifications.unreadCount + alerts.unread(in: snapshot) }
    private var title: String {
        FamilyModeCopy.title(.observer, settings.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                    FamilyObserverHeaderMap()
                        .aspectRatio(2.35, contentMode: .fit)
                        .frame(maxHeight: 188)
                        .frame(maxWidth: .infinity)
                    Text(title)
                        .font(IumrahType.display)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                    if let summary = copy.homeSummary(snapshot) {
                        Text(summary)
                            .font(IumrahType.body)
                            .foregroundStyle(.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, IumrahDesign.pagePadding)
                            .privacySensitive()
                    }
                }
                .padding(.bottom, IumrahFoundation.Space.lg)
                .background(Color.black)
                FamilyRecipientHome(openInvitation: openInvitation)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
            }
        }
        .scrollBounceBehavior(.always)
        .background(Color.iumrahPageBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if chromeStyle == .drawer {
                ToolbarItem(placement: .topBarLeading) {
                    Button { chrome.openSidebar() } label: { Image(systemName: "line.3.horizontal") }
                        .accessibilityLabel(copy.menu)
                }
            }
            ToolbarItem(placement: .principal) {
                Image("HeaderWordmarkLight")
                    .resizable().renderingMode(.template).scaledToFit()
                    .frame(maxWidth: 124, maxHeight: 32)
                    .foregroundStyle(.white)
                    .accessibilityLabel("iumrah")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { home.present(.inbox) } label: {
                    Image(systemName: unread > 0 ? "bell.badge" : "bell")
                }
                .accessibilityLabel(IumrahNavigationCopy.notifications(settings.language))
                .accessibilityValue(String(unread))
            }
        }
        .accessibilityIdentifier("family.observer.home")
    }
}

/// One soft sweep across the client's existing vector artwork. No coordinates,
/// pins, frame timer or continuing animation when this tab is idle.
private struct FamilyObserverHeaderMap: View {
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.scenePhase) private var phase
    @State private var swept = false

    private var animate: Bool { active && phase == .active && !reduceMotion && !reduceTransparency }

    var body: some View {
        IumrahTabMap()
            .overlay {
                if animate {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.42)
                            .offset(x: proxy.size.width * (swept ? 1.0 : -0.42))
                    }
                    .mask { IumrahTabMap() }
                    .onAppear {
                        if !swept {
                            withAnimation(.easeInOut(duration: 1.9)) { swept = true }
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// All three invitation sources lead to the same explicit confirmation.
/// Leaving the screen is distinct from declining an invitation or accepting it.
struct FamilyInvitationEntry: View {
    let invitation: FamilyInvitation?
    let onContinue: () -> Void
    let onBack: (() -> Void)?

    let onDismiss: () -> Void
    let onAccount: (() -> Void)?

    init(invitation: FamilyInvitation?, onContinue: @escaping () -> Void, onBack: (() -> Void)? = nil,
         onDismiss: (() -> Void)? = nil, onAccount: (() -> Void)? = nil) {
        self.invitation = invitation
        self.onContinue = onContinue
        self.onBack = onBack
        self.onDismiss = onDismiss ?? onContinue
        self.onAccount = onAccount
    }

    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scanning = false
    @EnvironmentObject private var together: TogetherStore
    @State private var pendingTogether: TogetherTicket?
    @State private var manual = false
    @State private var input = ""
    @State private var invalid = false
    @State private var parsed: FamilyInvitation?
    @State private var processing = false
    @FocusState private var editing: Bool
    @AccessibilityFocusState private var focusError: Bool

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var current: FamilyInvitation? { parsed ?? invitation }
    private var title: String { current != nil ? copy.invitation : (manual ? copy.code : copy.connect) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
                    if !manual && current == nil {
                        IumrahOrbitAdaptive(maxDiameter: typeSize.isAccessibilitySize ? 120 : 184.8,
                            logo: Image("HeaderWordmarkLight"),
                            pinnedSymbol: "person.2.fill",
                            isActive: !scanning)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                        Text(title)
                            .font(IumrahType.display)
                            .accessibilityAddTraits(.isHeader)
                            .fixedSize(horizontal: false, vertical: true)
                        if current == nil {
                            Text(manual ? copy.codeInstructions : copy.choose)
                                .foregroundStyle(Color.iumrahMuted)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if invalid {
                        Label(copy.invalid, systemImage: "exclamationmark.circle")
                            .font(IumrahType.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityFocused($focusError)
                            .accessibilityIdentifier("family.invitation.invalid")
                    }
                    if let current {
                        FamilyRecipientPreview(invitation: current, processing: $processing, onContinue: onContinue,
                                               onDismiss: onDismiss, onAccount: onAccount)
                            .id(current.id)
                    } else if manual {
                        manualForm
                    } else {
                        choices
                    }
                    Button(onBack == nil || current != nil ? IumrahNavigationCopy.close(settings.language) : copy.skip) {
                        clearInput()
                        onDismiss()
                    }
                    .buttonStyle(IumrahActionButtonStyle(appearance: .tertiary))
                    .disabled(processing)
                    .accessibilityIdentifier("family.invitation.continue")
                }
                .frame(maxWidth: 500, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
            .background(Color.iumrahPageBackground)
            .toolbar {
                if manual || parsed != nil || onBack != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: goBack) { Image(systemName: "chevron.backward") }
                            .accessibilityLabel(L10n.text("back", settings.language))
                            .disabled(processing)
                            .accessibilityIdentifier("family.invitation.back")
                    }
                }
            }
            .animation(reduceMotion ? nil : IumrahFoundation.Motion.change, value: manual)
            .animation(reduceMotion ? nil : IumrahFoundation.Motion.change, value: current?.id)
            .onChange(of: invitation) { _, _ in
                scanning = false
                processing = false
                manual = false
                parsed = nil
                clearInput()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    scanning = false
                    clearInput()
                }
            }
            .onDisappear { clearInput() }
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit)
            .sheet(isPresented: $scanning, onDismiss: {
                if let pendingTogether {
                    self.pendingTogether = nil
                    together.sheet = .join(pendingTogether)
                }
            }) {
                FamilyQRScanner { result in
                    scanning = false
                    switch result {
                    case .valid(let link): showResult(link)
                    case .together(let ticket): pendingTogether = ticket
                    case .invalid: showResult(nil)
                    case .manual: beginManual()
                    case .cancel: break
                    }
                }
            }
            #endif
        }
    }

    private var choices: some View {
        VStack(spacing: IumrahFoundation.Space.sm) {
            Button(copy.enterCode, action: beginManual)
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("family.invitation.enterCode")
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit)
            if FamilyQRScanner.supported {
                Button {
                    invalid = false
                    scanning = true
                } label: {
                    Label(copy.scan, systemImage: "qrcode.viewfinder")
                }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .accessibilityIdentifier("family.invitation.scan")
            }
            #endif
        }
    }

    private var manualForm: some View {
        VStack(spacing: IumrahFoundation.Space.md) {
            SecureField(copy.code, text: $input)
                .privacySensitive()
                .focused($editing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .textContentType(.oneTimeCode)
                .font(IumrahType.regular(18))
                .textFieldStyle(.plain)
                .padding(.horizontal, IumrahFoundation.Space.fieldInset)
                .padding(.vertical, IumrahFoundation.Space.sm)
                .frame(minHeight: IumrahDesign.fieldHeight)
                .background(Color.iumrahRaisedBackground, in: Capsule())
                .accessibilityIdentifier("family.invitation.code")
                .submitLabel(.go)
                .onSubmit { validate() }
                .onChange(of: input) { _, next in
                    if !next.isEmpty { invalid = false }
                    if next.utf8.count > 512 { showResult(nil) }
                }
                .task { editing = true }
            Button(copy.open, action: validate)
                .buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("family.invitation.validate")
        }
    }

    private func beginManual() {
        clearInput()
        manual = true
    }
    private func goBack() {
        clearInput()
        if manual || parsed != nil {
            manual = false
            parsed = nil
        } else { onBack?() }
    }
    private func validate() {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        showResult(FamilyInvitation.parse(value))
    }
    private func showResult(_ link: FamilyInvitation?) {
        input = ""
        if let link {
            editing = false
            invalid = false
            manual = false
            parsed = link
        } else {
            invalid = true
            focusError = true
            IumrahHaptics.error()
        }
    }
    private func clearInput() {
        editing = false
        input = ""
        invalid = false
    }
}
