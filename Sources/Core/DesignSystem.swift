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
    static let iconControlSize = IumrahFoundation.Size.chromeDiameter
}

extension Color {
    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    static let iumrahSecurityBlue = adaptive(light: rgb(0x1D4ED8), dark: rgb(0x91CCFF))
    static let iumrahPageBackground = adaptive(
        light: .white,
        dark: .black
    )
    static let iumrahInk = adaptive(
        light: UIColor(red: 0.055, green: 0.055, blue: 0.060, alpha: 1),
        dark: UIColor(red: 0.965, green: 0.965, blue: 0.975, alpha: 1)
    )
    static let iumrahMuted = adaptive(
        light: UIColor(red: 0.375, green: 0.375, blue: 0.395, alpha: 1),
        dark: UIColor(red: 0.610, green: 0.610, blue: 0.640, alpha: 1)
    )
    static let iumrahAccent = adaptive(
        light: .black,
        dark: UIColor(red: 0.965, green: 0.965, blue: 0.975, alpha: 1)
    )
    static let iumrahOnAccent = adaptive(
        light: .white,
        dark: .black
    )
    static let iumrahPrimaryButtonBackground = adaptive(
        light: .black,
        dark: UIColor(red: 0.205, green: 0.205, blue: 0.220, alpha: 1)
    )
    static let iumrahPrimaryButtonText = Color.white
    static let iumrahLine = adaptive(
        light: UIColor(red: 0.930, green: 0.930, blue: 0.935, alpha: 1),
        dark: UIColor(red: 0.200, green: 0.200, blue: 0.215, alpha: 1)
    )
    static let iumrahCardBackground = adaptive(
        light: .white,
        dark: UIColor(red: 0.110, green: 0.110, blue: 0.120, alpha: 1)
    )
    static let iumrahRaisedBackground = adaptive(
        light: UIColor(red: 0.965, green: 0.965, blue: 0.968, alpha: 1),
        dark: UIColor(red: 0.165, green: 0.165, blue: 0.178, alpha: 1)
    )
    static let iumrahTertiaryBackground = adaptive(
        light: UIColor(red: 0.978, green: 0.978, blue: 0.980, alpha: 1),
        dark: UIColor(red: 0.135, green: 0.135, blue: 0.148, alpha: 1)
    )
    static let iumrahGraphite = Color(red: 0.09, green: 0.10, blue: 0.115)
    static let iumrahPhotoCardBackground = iumrahCardBackground
    static let iumrahPhotoRaisedBackground = iumrahRaisedBackground
    static let iumrahCareLight = iumrahSecurityBlue
    static let iumrahCareDark = iumrahPrimaryButtonBackground
}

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
    static var screenTitle: Font { display }
    static var sectionTitle: Font { .system(.title2, design: .default, weight: .bold) }
    static var cardTitle: Font { .system(.title3, design: .default, weight: .bold) }
    static var body: Font { .system(.body, design: .default) }
    static var secondary: Font { .system(.subheadline, design: .default) }
    static var caption: Font { .system(.caption, design: .default) }
    static var button: Font { .headline }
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

/// Status colors are shared by booking history and detail.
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
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(resolvedRole.color)
    }
}

/// The same continuous shape masks images and draws the interior hairline.
extension View {
    func iumrahSurface(radius: CGFloat = IumrahDesign.cardRadius,
                       fill: Color = .iumrahCardBackground, stroke: Color = .iumrahLine,
                       lineWidth: CGFloat = 0.75) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(stroke, lineWidth: lineWidth).allowsHitTesting(false) }
    }

    func iumrahCard() -> some View { modifier(IumrahCardModifier()) }
}

struct IumrahCardModifier: ViewModifier {
    var padding: CGFloat = IumrahDesign.cardPadding
    var surface: Color = .iumrahCardBackground
    var border: Color = .iumrahLine

    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .iumrahSurface(fill: surface, stroke: border)
    }
}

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
            .fixedSize(horizontal: false, vertical: true)
            .font(compact ? .system(.subheadline, weight: .semibold) : IumrahType.button)
            .padding(.horizontal, IumrahFoundation.Space.fieldInset)
            .padding(.vertical, compact ? IumrahFoundation.Space.xs : IumrahFoundation.Space.sm)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(minHeight: compact ? IumrahFoundation.Size.minimumTapTarget : IumrahDesign.controlHeight)
            .foregroundStyle(ink)
            .background(surface, in: Capsule())
            .overlay {
                if appearance == .outline {
                    Capsule().strokeBorder(Color.iumrahLine,
                                          lineWidth: 1).allowsHitTesting(false)
                }
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? (pressed ? 0.76 : 1) : 0.45)
            .animation(reduceMotion ? nil : IumrahFoundation.Motion.press, value: pressed)
    }

    private var defaultInk: Color {
        switch appearance {
        case .primary: return .iumrahPrimaryButtonText
        case .destructive: return .white
        default: return .iumrahInk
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

extension View {
    func iumrahControlSurface<S: Shape>(in shape: S, tint: Color? = nil) -> some View {
        background {
            shape.fill(Color.iumrahRaisedBackground)
                .overlay { if let tint { shape.fill(tint) } }
        }
    }
}

struct IumrahIconButton: View {
    @Environment(\.isEnabled) private var isEnabled
    let systemName: String
    var size: CGFloat = IumrahDesign.iconControlSize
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
                .iumrahControlSurface(in: Circle(), tint: tint ?? (foreground == .white ? Color.black.opacity(0.72) : nil))
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel ?? systemName)
    }
}
