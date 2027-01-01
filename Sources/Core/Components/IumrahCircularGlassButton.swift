import SwiftUI

extension View {
    /// Apply to an icon-only Button. The platform owns its material,
    /// contrast, hit feedback and accessibility appearance.
    func iumrahCircularGlassButton(size: ControlSize = .large) -> some View {
        modifier(IumrahCircularGlassButton(size: size))
    }
}

private struct IumrahCircularGlassButton: ViewModifier {
    let size: ControlSize

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 26.0, macCatalyst 26.0, *) {
                content.buttonStyle(.glass)
            } else {
                content.buttonStyle(.bordered)
            }
        }
        .buttonBorderShape(.circle)
        .controlSize(size)
        // Let the system size its circle before reserving the interaction area.
        .fixedSize()
        .frame(minWidth: IumrahFoundation.Size.minimumTapTarget,
               minHeight: IumrahFoundation.Size.minimumTapTarget)
        .contentShape(.interaction, Rectangle())
    }
}
