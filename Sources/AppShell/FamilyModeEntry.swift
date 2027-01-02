import SwiftUI

/// Present only on a fresh launch without an invitation. The host owns
/// navigation, so tapping a choice never persists a partially selected role.
struct FamilyModeEntry: View {
    let choose: (FamilyMode) -> Void
    let signIn: () -> Void
    let checkingTrips: Bool

    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var choosingLanguage = false

    private var language: AppSettingsStore.Language { settings.language }
    private static let services: [IumrahOrbitV5Service] = [
        .init(id: "pilgrim", symbol: FamilyMode.pilgrim.symbol),
        .init(id: "observer", symbol: FamilyMode.observer.symbol)
    ]

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: IumrahFoundation.Space.xs) {
                    Button { choosingLanguage = true } label: {
                        Label(language.title, systemImage: "globe")
                    }
                    .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, fillsWidth: false, compact: true))
                    .accessibilityIdentifier("family.entry.language")
                    .frame(maxWidth: .infinity, alignment: .trailing)

                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
                        IumrahOrbitAdaptive(
                            maxDiameter: proxy.size.height < 750 || typeSize.isAccessibilitySize ? 126 : 184.8,
                            logo: Image("HeaderWordmarkLight"),
                            services: reduceMotion ? [] : Self.services,
                            isActive: !choosingLanguage && together.sheet == nil
                        )
                        .accessibilityHidden(true)

                        Text(FamilyModeCopy.welcome(language))
                            .font(IumrahType.display)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("family.entry.title")

                        VStack(spacing: IumrahFoundation.Space.sm) {
                            option(.pilgrim).disabled(checkingTrips)
                            option(.observer)
                            Button {
                                IumrahHaptics.selection()
                                together.scan()
                            } label: {
                                Label(FamilyObserverCopy(language: language).scan, systemImage: "qrcode.viewfinder")
                            }
                            .buttonStyle(IumrahPrimaryButtonStyle())
                            .accessibilityIdentifier("family.entry.scan")
                        }

                        if !account.isAuthenticated {
                            Button(FamilyModeCopy.signIn(language), action: signIn)
                                .buttonStyle(IumrahSecondaryButtonStyle())
                                .accessibilityIdentifier("family.entry.signIn")
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: 620)
                .padding(IumrahFoundation.Space.page)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Color.iumrahInk)
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .sheet(isPresented: $choosingLanguage) {
            NavigationStack { IumrahLanguageSelectionSheet(currentLanguage: language) }
        }
    }

    private func option(_ mode: FamilyMode) -> some View {
        Button { choose(mode) } label: {
            HStack(spacing: IumrahFoundation.Space.sm) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: mode.symbol)
                        .font(.title2)
                        .frame(width: 36)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    Text(FamilyModeCopy.choice(mode, language)).font(.headline)
                    Text(FamilyModeCopy.detail(mode, language))
                        .font(IumrahType.secondary)
                        .foregroundStyle(Color.iumrahMuted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if checkingTrips && mode == .pilgrim {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.forward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.iumrahMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(IumrahFoundation.Space.md)
            .frame(minHeight: IumrahFoundation.Size.buttonHeight)
            .iumrahSurface(radius: IumrahFoundation.Radius.smallCard)
            .contentShape(RoundedRectangle(cornerRadius: IumrahFoundation.Radius.smallCard, style: .continuous))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(FamilyChoiceStyle())
        .accessibilityIdentifier("family.entry." + mode.rawValue)
    }
}

private struct FamilyChoiceStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(reduceMotion ? nil : IumrahFoundation.Motion.press, value: configuration.isPressed)
    }
}

/// The parent controls the lifetime. This view has no timer, server dependency
/// or ownership of the underlying navigation stacks.
struct FamilyModeTransition: View {
    let destination: FamilyMode
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingCaption = false

    var body: some View {
        let caption = FamilyModeCopy.switching(destination, settings.language)
        GeometryReader { proxy in
            ViewThatFits(in: .vertical) {
                VStack(spacing: IumrahFoundation.Space.lg) {
                    IumrahOrbitV5(
                        diameter: max(1, min(184.8, proxy.size.width * 0.8, proxy.size.height * 0.42)),
                        logo: Image("HeaderWordmarkLight"),
                        accessibilityTitle: caption,
                        pinnedSymbol: destination.symbol,
                        pinRevealDuration: 0.55
                    )
                    .id(destination.rawValue)
                    .accessibilityHidden(true)

                    Text(caption)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(reduceMotion || showingCaption ? 1 : 0)
                }
                // On a very short window at large accessibility sizes the
                // destination takes priority over the decorative animation.
                Label(FamilyModeCopy.title(destination, settings.language), systemImage: destination.symbol)
                    .minimumScaleFactor(0.75)
            }
            .font(.headline)
            .foregroundStyle(Color.iumrahInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, IumrahFoundation.Space.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(caption))
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("family.switch." + destination.rawValue)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.22).delay(0.12)) { showingCaption = true }
        }
    }
}
