import SwiftUI

/// Forms are opaque; only a search surface opts into native Liquid Glass.
/// These are presentation roles, never validation or authentication rules.
enum IumrahFieldKind: Equatable {
    case standard
    case search
    case multiline
    case oneTimeCode
}

/// Styling for an existing input row (including compound phone/date/search rows).
/// Callers that already own focus keep it; pass the focus state to this surface.
private struct IumrahFieldSurfaceModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    let kind: IumrahFieldKind
    let focused: Bool
    let invalid: Bool

    private var outlineColor: Color {
        invalid ? Color.red : focused ? Color.primary.opacity(0.65) : Color.primary.opacity(0.09)
    }

    func body(content: Content) -> some View {
        let row = content
            .font(IumrahType.body)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, IumrahFoundation.Space.fieldInset)
            .padding(.vertical, kind == .multiline ? IumrahFoundation.Space.sm : IumrahFoundation.Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: IumrahDesign.fieldHeight)
        Group {
            switch kind {
            case .search:
                row.iumrahGlass(in: Capsule(), interactive: false, chrome: true)
                    .overlay {
                        if invalid || focused {
                            Capsule().strokeBorder(outlineColor, lineWidth: 1.5).allowsHitTesting(false)
                        }
                    }
            case .multiline:
                row.background(Color.iumrahRaisedBackground,
                    in: RoundedRectangle(cornerRadius: IumrahFoundation.Radius.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: IumrahFoundation.Radius.card, style: .continuous)
                            .strokeBorder(outlineColor, lineWidth: invalid || focused ? 1.5 : 0.75)
                            .allowsHitTesting(false)
                    }
            case .standard, .oneTimeCode:
                row.background(Color.iumrahRaisedBackground, in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(outlineColor, lineWidth: invalid || focused ? 1.5 : 0.75)
                            .allowsHitTesting(false)
                    }
            }
        }
        .opacity(isEnabled ? 1 : 0.55)
    }
}

/// Wraps a single TextField/SecureField/TextEditor without replacing its binding,
/// keyboard, AutoFill, submit action, input filters or existing validation.
private struct IumrahInputModifier: ViewModifier {
    @FocusState private var focused: Bool
    let kind: IumrahFieldKind
    let symbol: String?
    let invalid: Bool

    func body(content: Content) -> some View {
        HStack(spacing: IumrahFoundation.Space.sm) {
            if let symbol = symbol ?? (kind == .search ? "magnifyingglass" : nil) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            content
                .textFieldStyle(.plain)
                .focused($focused)
                .monospacedDigitIfNeeded(kind == .oneTimeCode)
        }
        .iumrahFieldSurface(kind, focused: focused, invalid: invalid)
    }
}

private extension View {
    @ViewBuilder func monospacedDigitIfNeeded(_ enabled: Bool) -> some View {
        if enabled { self.monospacedDigit() } else { self }
    }
}

extension View {
    /// Prefer this for standalone inputs without an external FocusState.
    func iumrahField(_ kind: IumrahFieldKind = .standard, symbol: String? = nil,
                     invalid: Bool = false) -> some View {
        modifier(IumrahInputModifier(kind: kind, symbol: symbol, invalid: invalid))
    }

    /// Use on compound controls or fields with a pre-existing FocusState.
    func iumrahFieldSurface(_ kind: IumrahFieldKind = .standard,
                            focused: Bool = false, invalid: Bool = false) -> some View {
        modifier(IumrahFieldSurfaceModifier(kind: kind, focused: focused, invalid: invalid))
    }
}

/// A reusable checkmark driven by the caller's confirmed-success state.
/// Never plays sound or changes booking/payment state itself.
struct IumrahSuccessMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let revealed: Bool
    var size: CGFloat = 64

    private var mark: some View {
        Image(systemName: revealed ? "checkmark.circle.fill" : "circle")
            .font(.system(size: size, weight: .regular))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(Color.primary)
    }

    var body: some View {
        Group {
            if reduceMotion {
                mark
            } else {
                mark
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: revealed)
                    .animation(IumrahFoundation.Motion.entrance, value: revealed)
            }
        }
        .frame(minWidth: size, minHeight: size)
        .accessibilityHidden(true)
    }
}
