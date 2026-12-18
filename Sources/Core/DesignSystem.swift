import SwiftUI
import UIKit

enum IumrahDesign {
    // Compatibility names used by existing screens. Foundation owns geometry.
    static let pagePadding = IumrahFoundation.Space.page
    static let cardPadding = IumrahFoundation.Space.cardInset
    static let cardSpacing = IumrahFoundation.Space.md
    static let sectionSpacing = IumrahFoundation.Space.section
    static let cardRadius = IumrahFoundation.Radius.card
    static let heroRadius = IumrahFoundation.Radius.hero
    static let compactRadius = IumrahFoundation.Radius.control
    static let controlHeight = IumrahFoundation.Size.buttonHeight
    static let fieldHeight = IumrahFoundation.Size.fieldHeight
    static let glassIconSize = IumrahFoundation.Size.chromeDiameter
}

private extension UIColor {
    static let iumrahPage = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? .systemBackground
            : UIColor(red: 242/255, green: 242/255, blue: 247/255, alpha: 1)
    }

    static let iumrahCard = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? .secondarySystemBackground
            : .white
    }

    static let iumrahRaised = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.16, alpha: 1)
            : UIColor(red: 242/255, green: 242/255, blue: 247/255, alpha: 1)
    }

    static let iumrahPrimaryButton = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.96, alpha: 1)
            : UIColor(white: 17/255, alpha: 1)
    }

    static let iumrahPrimaryButtonText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.07, green: 0.075, blue: 0.085, alpha: 1)
            : UIColor.white
    }

    // Legacy names remain for compatibility. Care artwork is migrated separately.
    static let iumrahCareDark = UIColor(red: 14/255, green: 36/255, blue: 34/255, alpha: 1)
    static let iumrahCareLight = UIColor(red: 116/255, green: 161/255, blue: 135/255, alpha: 1)

    // Adaptive opaque/translucent content surface used over photography.
    // Unlike Liquid Glass this is a content card, so its contrast is deterministic
    // in both appearances and semantic text remains readable.
    static let iumrahPhotoCard = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.105, alpha: 0.975)
            : UIColor(white: 1.0, alpha: 0.975)
    }

    static let iumrahPhotoRaised = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.16, alpha: 0.96)
            : UIColor(white: 0.95, alpha: 0.96)
    }
}

extension Color {
    static let iumrahPageBackground = Color(uiColor: .iumrahPage)
    static let iumrahCardBackground = Color(uiColor: .iumrahCard)
    static let iumrahRaisedBackground = Color(uiColor: .iumrahRaised)
    static let iumrahPrimaryButtonBackground = Color(uiColor: .iumrahPrimaryButton)
    static let iumrahPrimaryButtonText = Color(uiColor: .iumrahPrimaryButtonText)
    static let iumrahGraphite = Color(red: 0.09, green: 0.10, blue: 0.115)
    // Compatibility roles for the new Flight-First journey UI. These do not
    // change the original shared header, card, button or tab appearances.
    static let iumrahRoyalViolet = Color(red: 102.0 / 255, green: 54.0 / 255, blue: 217.0 / 255)
    static let iumrahInk = Color.primary
    static let iumrahMuted = Color.secondary

    static let iumrahCareDark = Color(uiColor: .iumrahCareDark)
    static let iumrahCareLight = Color(uiColor: .iumrahCareLight)
    static let iumrahPhotoCardBackground = Color(uiColor: .iumrahPhotoCard)
    static let iumrahPhotoRaisedBackground = Color(uiColor: .iumrahPhotoRaised)
}

/// One SF Pro type scale. Existing localisation resources are not modified.
enum IumrahType {
    static func regular(_ size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .system(size: UIFontMetrics(forTextStyle: uiStyle(textStyle)).scaledValue(for: size), weight: .regular, design: .default)
    }
    static func bold(_ size: CGFloat, relativeTo textStyle: Font.TextStyle = .headline) -> Font {
        .system(size: UIFontMetrics(forTextStyle: uiStyle(textStyle)).scaledValue(for: size), weight: .bold, design: .default)
    }
    private static func uiStyle(_ style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .caption: return .caption1
        case .caption2: return .caption2
        case .footnote: return .footnote
        case .callout: return .callout
        default: return .body
        }
    }
    // Semantic roles use SwiftUI's native Dynamic Type rather than fixed sizes.
    static var display: Font { .system(.largeTitle, design: .default, weight: .bold) }
    static var screenTitle: Font { .system(.title, design: .default, weight: .semibold) }
    static var sectionTitle: Font { .system(.title2, design: .default, weight: .semibold) }
    static var cardTitle: Font { .system(.headline, design: .default, weight: .semibold) }
    static var body: Font { .system(.body, design: .default) }
    static var secondary: Font { .system(.subheadline, design: .default) }
    static var caption: Font { .system(.caption, design: .default) }
    static var button: Font { .system(.body, design: .default, weight: .semibold) }
}

// MARK: - Semantic icon language

/// A restrained semantic palette for content icons. Color is a navigation aid,
/// not decoration: the same kind of information keeps the same family across
/// Account, Booking, Hotels, Care, checkout and supporting screens.
enum IumrahIconRole: Hashable {
    case accent
    case travel
    case hotel
    case booking
    case umrah
    case care
    case profile
    case phone
    case mail
    case message
    case connectivity
    case device
    case gift
    case search
    case rating
    case calendar
    case location
    case security
    case notification
    case appearance
    case language
    case settings
    case document
    case payment
    case waiting
    case paymentPending
    case confirmed
    case ready
    case inTrip
    case completed
    case telegram
    case whatsapp
    case transfer
    case success
    case warning
    case destructive
    case neutral

    /// Only operational states carry a semantic color. Category icons stay monochrome.
    var isStatus: Bool {
        switch self {
        case .waiting, .paymentPending, .confirmed, .ready, .completed,
             .success, .warning, .destructive: return true
        default: return false
        }
    }

    var color: Color {
        switch self {
        case .waiting, .paymentPending, .warning: return Color(uiColor: .systemOrange)
        case .confirmed, .ready, .completed, .success: return Color(uiColor: .systemGreen)
        case .destructive: return Color(uiColor: .systemRed)
        default: return Color.primary
        }
    }

    static func inferred(from systemName: String) -> IumrahIconRole {
        let name = systemName.lowercased()

        if name.contains("trash") || name.contains("delete") { return .destructive }
        if name.contains("exclamation") || name.contains("warning") { return .warning }
        if name.contains("checkmark") || name.contains("seal") { return .success }
        if name.contains("creditcard") || name.contains("wallet") || name.contains("dollarsign") || name.contains("banknote") { return .payment }
        if name.contains("passport") || name.contains("doc") || name.contains("text.rectangle") || name.contains("id") { return .document }
        if name.contains("lock") || name.contains("shield") || name.contains("key") || name.contains("faceid") || name.contains("touchid") { return .security }
        if name.contains("bell") { return .notification }
        if name.contains("simcard") || name.contains("wifi") || name.contains("antenna") || name.contains("network") { return .connectivity }
        if name.contains("iphone") || name.contains("ipad") || name.contains("desktopcomputer") || name.contains("laptopcomputer") || name.contains("apps.iphone") { return .device }
        if name.contains("gift") { return .gift }
        if name.contains("magnifyingglass") || name.contains("scope") { return .search }
        if name.contains("star") { return .rating }
        if name.contains("lefthalf") || name.contains("sun.") || name == "sun.max.fill" || name.contains("paintpalette") { return .appearance }
        if name.contains("globe") || name.contains("character") { return .language }
        if name.contains("gear") || name.contains("slider") || name.contains("switch") { return .settings }
        if name.contains("mappin") || name.contains("location") || name.contains("map") { return .location }
        if name.contains("calendar") { return .calendar }
        if name.contains("clock") || name.contains("timer") { return .calendar }
        if name.contains("phone") { return .phone }
        if name.contains("envelope") || name.contains("mail") { return .mail }
        if name.contains("paperplane") || name.contains("message") || name.contains("bubble") || name.contains("chat") { return .message }
        if name.contains("heart") { return .care }
        if name.contains("building") || name.contains("bed") || name.contains("hotel") { return .hotel }
        if name.contains("suitcase") || name.contains("briefcase") || name.contains("ticket") { return .booking }
        if name.contains("airplane") || name.contains("car") || name.contains("bus") || name.contains("tram") || name.contains("ferry") { return .travel }
        if name.contains("book") || name.contains("moon.stars") || name.contains("hands") || name.contains("sparkles") { return .umrah }
        if name.contains("person") || name.contains("figure") { return .profile }
        if name.contains("plus") { return .accent }
        return .neutral
    }
}

/// One status = one color everywhere in the app. These are semantic state colors,
/// not decorative accents and never Liquid Glass tints.
enum IumrahBookingStatusVisual {
    static func role(for status: String) -> IumrahIconRole {
        switch status.uppercased() {
        case "NEW", "AVAILABILITY_CHECK": return .waiting
        case "PAYMENT_PENDING": return .paymentPending
        case "PAID", "BOOKING_CONFIRMED": return .confirmed
        case "DOCUMENTS_READY", "READY_TO_TRAVEL": return .ready
        case "IN_TRIP": return .inTrip
        case "COMPLETED": return .completed
        case "CANCELLED": return .destructive
        default: return .booking
        }
    }

    static func color(for status: String) -> Color { role(for: status).color }

    static func symbol(for status: String) -> String {
        switch status.uppercased() {
        case "NEW", "AVAILABILITY_CHECK": return "clock.fill"
        case "PAYMENT_PENDING": return "creditcard.fill"
        case "PAID", "BOOKING_CONFIRMED": return "checkmark.circle.fill"
        case "DOCUMENTS_READY", "READY_TO_TRAVEL": return "checkmark.seal.fill"
        case "IN_TRIP": return "location.fill"
        case "COMPLETED": return "flag.checkered"
        case "CANCELLED": return "xmark.circle.fill"
        default: return "suitcase.fill"
        }
    }
}

enum IumrahIconBadgeShape {
    case squircle
    case circle
}

/// Solid content icon badge. This intentionally never uses Liquid Glass.
/// It is the default for information rows, settings, cards and section headers.
struct IumrahIconBadge: View {
    let systemName: String
    var role: IumrahIconRole? = nil
    var tint: Color? = nil
    var size: CGFloat = 42
    var symbolSize: CGFloat = 16
    var cornerRadius: CGFloat = 14
    var shape: IumrahIconBadgeShape = .squircle

    private var resolvedRole: IumrahIconRole {
        role ?? IumrahIconRole.inferred(from: systemName)
    }

    private var resolvedColor: Color { tint ?? (resolvedRole.isStatus ? resolvedRole.color : Color.iumrahRaisedBackground) }

    private var symbolColor: Color {
        if tint != nil { return .white }
        switch resolvedRole {
        case .waiting, .paymentPending, .warning, .confirmed, .ready, .completed, .success:
            return .black
        case .destructive: return .white
        default: return .primary
        }
    }

    @ViewBuilder
    var body: some View {
        let safeName = UIImage(systemName: systemName) == nil ? (resolvedRole == .document ? "doc.text.fill" : "square.grid.2x2") : systemName
        let symbol = Image(systemName: safeName)
            .font(.system(size: symbolSize, weight: .semibold))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(symbolColor)
            .frame(width: size, height: size)

        switch shape {
        case .squircle:
            symbol
                .background(resolvedColor, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        case .circle:
            symbol
                .background(resolvedColor, in: Circle())
        }
    }
}

/// Small semantic SF Symbol without a badge, for inline metadata.
struct IumrahInlineIcon: View {
    let systemName: String
    var role: IumrahIconRole? = nil
    var size: CGFloat = 14

    var body: some View {
        let resolvedRole = role ?? IumrahIconRole.inferred(from: systemName)
        Image(systemName: systemName)
            .font(.system(size: size, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(resolvedRole.color)
    }
}

struct IumrahCardModifier: ViewModifier {
    var padding: CGFloat = IumrahDesign.cardPadding
    var surface: Color = .iumrahCardBackground
    var border: Color = Color.primary.opacity(0.095)
    var elevated = true

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(surface)
            .clipShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                    .strokeBorder(border, lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(elevated ? 0.045 : 0), radius: elevated ? 18 : 0, y: elevated ? 8 : 0)
    }
}

struct IumrahMarketingCardModifier: ViewModifier {
    var dark: Bool

    func body(content: Content) -> some View {
        content
            .padding(IumrahDesign.cardPadding)
            .background {
                RoundedRectangle(cornerRadius: IumrahDesign.heroRadius, style: .continuous)
                    .fill(
                        dark
                        ? LinearGradient(colors: [Color.iumrahSignatureBlack, Color(white: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color.iumrahCardBackground, Color.iumrahCardBackground], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: IumrahDesign.heroRadius, style: .continuous)
                    .strokeBorder(dark ? Color.white.opacity(0.08) : Color.primary.opacity(0.075), lineWidth: 0.7)
            }
            .shadow(color: .black.opacity(dark ? 0.14 : 0.045), radius: 20, y: 9)
    }
}

extension View {
    func iumrahCard() -> some View { modifier(IumrahCardModifier()) }
    func iumrahMarketingCard(dark: Bool = false) -> some View { modifier(IumrahMarketingCardModifier(dark: dark)) }
}

/// Shared opaque CTA and secondary action geometry. Glass is reserved for explicit chrome.
enum IumrahActionAppearance: Equatable {
    case primary, secondary, outline, tertiary, destructive
}

struct IumrahActionButtonStyle: ButtonStyle {
    var appearance: IumrahActionAppearance
    var fillsWidth = true
    var compact = false
    var foreground: Color? = nil
    var destructiveTint: Color = .red

    func makeBody(configuration: Configuration) -> some View {
        IumrahActionButtonBody(label: configuration.label, pressed: configuration.isPressed,
            appearance: appearance, fillsWidth: fillsWidth, compact: compact,
            foreground: foreground, destructiveTint: destructiveTint)
    }
}

private struct IumrahActionButtonBody<Label: View>: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: Label
    let pressed: Bool
    let appearance: IumrahActionAppearance
    let fillsWidth: Bool
    let compact: Bool
    let foreground: Color?
    let destructiveTint: Color

    var body: some View {
        let ink: Color = foreground ?? defaultInk
        label
            .multilineTextAlignment(.center)
            .font(compact ? .system(.subheadline, weight: .semibold) : IumrahType.button)
            .padding(.horizontal, IumrahFoundation.Space.fieldInset)
            .padding(.vertical, compact ? IumrahFoundation.Space.xs : IumrahFoundation.Space.sm)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(minHeight: compact ? IumrahFoundation.Size.minimumTapTarget : IumrahDesign.controlHeight)
            .foregroundStyle(ink)
            .background(surface, in: Capsule())
            .overlay {
                if appearance == .outline || appearance == .secondary {
                    Capsule().strokeBorder(ink.opacity(appearance == .outline ? 0.22 : 0.08),
                                          lineWidth: 1).allowsHitTesting(false)
                }
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.45)
            .brightness(pressed && reduceMotion ? -0.04 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : IumrahFoundation.Motion.press, value: pressed)
    }

    private var defaultInk: Color {
        switch appearance {
        case .primary: return .iumrahPrimaryButtonText
        case .destructive: return .white
        default: return .primary
        }
    }
    private var surface: Color {
        switch appearance {
        case .primary: return .iumrahPrimaryButtonBackground
        case .secondary: return .iumrahRaisedBackground
        case .destructive: return destructiveTint
        case .outline, .tertiary: return .clear
        }
    }
}

/// Existing call sites inherit the unified style without changing their actions.
struct IumrahPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IumrahActionButtonStyle(appearance: .primary).makeBody(configuration: configuration)
    }
}

struct IumrahSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IumrahActionButtonStyle(appearance: .secondary).makeBody(configuration: configuration)
    }
}

/// Explicit native Liquid Glass for floating or contextual action controls.
struct IumrahGlassActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fillsWidth = true
    var tint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(IumrahType.button)
            .multilineTextAlignment(.center)
            .padding(.horizontal, IumrahFoundation.Space.fieldInset)
            .padding(.vertical, IumrahFoundation.Space.sm)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(minHeight: IumrahFoundation.Size.navigationCapsuleHeight)
            .foregroundStyle(Color.primary)
            .contentShape(Capsule())
            .iumrahGlass(in: Capsule(), interactive: isEnabled, tint: tint, chrome: true)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

enum IumrahHaptics {
    static func soft() {
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.prepare()
        generator.impactOccurred()
    }

    static func selection() {
        let generator = UISelectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
    }

    static func success() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }

    static func error() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.error)
    }
}

private struct IumrahGlassModifier<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    let interactive: Bool
    let tint: Color?
    let allowsStaticGlass: Bool
    let chrome: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), (chrome || allowsStaticGlass), !reduceTransparency {
            // Liquid Glass is opt-in chrome only. `interactive` changes the glass
            // response after a control has been classified as chrome; it no longer
            // turns ordinary content controls into glass by itself.
            if let tint {
                content.glassEffect(.regular.interactive(interactive).tint(tint), in: shape)
            } else {
                content.glassEffect(.regular.interactive(interactive), in: shape)
            }
        } else if chrome || allowsStaticGlass {
            // iOS 17–18: solid semantic surface, not a simulated glass material.
            content.background {
                shape.fill(Color.iumrahRaisedBackground)
                    .overlay { if let tint { shape.fill(tint) } }
                    .overlay { shape.stroke(Color.primary.opacity(0.08), lineWidth: 0.75) }
            }
        } else {
            // Ordinary content keeps its existing visual language, not Liquid Glass.
            content
                .background(tint ?? Color.iumrahRaisedBackground, in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.07), lineWidth: 0.7))
        }
    }
}

extension View {
    func iumrahGlass<S: Shape>(
        in shape: S,
        interactive: Bool = false,
        tint: Color? = nil,
        allowsStaticGlass: Bool = false,
        chrome: Bool = false
    ) -> some View {
        modifier(IumrahGlassModifier(
            shape: shape,
            interactive: interactive,
            tint: tint,
            allowsStaticGlass: allowsStaticGlass,
            chrome: chrome
        ))
    }
}

/// Canonical floating icon control used throughout the app.
/// Its iOS 26 appearance is entirely provided by Apple's Liquid Glass API.
struct IumrahGlassIconButton: View {
    @Environment(\.isEnabled) private var isEnabled
    let systemName: String
    var size: CGFloat = IumrahDesign.glassIconSize
    var fontSize: CGFloat = 17
    var foreground: Color? = nil
    var tint: Color? = nil
    var accessibilityLabel: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            IumrahHaptics.selection()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: fontSize, weight: .semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(foreground ?? Color.primary)
                .frame(width: max(IumrahFoundation.Size.minimumTapTarget, size),
                       height: max(IumrahFoundation.Size.minimumTapTarget, size))
                .contentShape(Circle())
                .iumrahGlass(in: Circle(), interactive: isEnabled, tint: tint, chrome: true)
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel ?? systemName)
    }
}

/// Canonical glass surface for compact floating information and controls.
struct IumrahGlassSurface<Content: View>: View {
    var radius: CGFloat = 22
    var interactive = false
    var tint: Color? = nil
    private let content: Content

    init(
        radius: CGFloat = 22,
        interactive: Bool = false,
        tint: Color? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.radius = radius
        self.interactive = interactive
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        content.iumrahGlass(
            in: RoundedRectangle(cornerRadius: radius, style: .continuous),
            interactive: interactive,
            tint: tint,
            allowsStaticGlass: true,
            chrome: true
        )
    }
}

/// Groups nearby native Liquid Glass elements so iOS 26 can sample and morph
/// them as one visual system. Older iOS versions simply render the content.
struct IumrahGlassGroup<Content: View>: View {
    let spacing: CGFloat?
    private let content: Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    @ViewBuilder
    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

// MARK: - Flight-first journey progress
/// 1 Flights → 2 Hotels → 3 Transfer → 4 Package. This is presentation
/// only; the existing JourneyStore and booking services own actual state.
struct IumrahJourneyFlowSteps: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let activeStep: Int

    private var titles: [String] {
        switch settings.language {
        case .russian: return ["Рейсы", "Отели", "Трансфер", "Итог"]
        case .uzbek: return ["Reyslar", "Mehmonxona", "Transfer", "Yakun"]
        case .uzbekCyrillic: return ["Рейслар", "Меҳмонхона", "Трансфер", "Якун"]
        default: return ["Flights", "Hotels", "Transfer", "Review"]
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(1...4, id: \.self) { step in
                VStack(spacing: 5) {
                    ZStack {
                        Circle()
                            .fill(step <= activeStep ? Color.iumrahPrimaryButtonBackground : Color.iumrahRaisedBackground)
                            .frame(width: 30, height: 30)
                        if step < activeStep {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.iumrahPrimaryButtonText)
                                .font(.system(size: 12, weight: .bold))
                        } else {
                            Text(String(step))
                                .foregroundStyle(step == activeStep ? Color.iumrahPrimaryButtonText : Color.iumrahMuted)
                                .font(IumrahType.bold(12, relativeTo: .caption))
                        }
                    }
                    Text(titles[step-1])
                        .font(IumrahType.regular(11, relativeTo: .caption2))
                        .foregroundStyle(step == activeStep ? Color.iumrahInk : Color.iumrahMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(step == activeStep ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 13)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

