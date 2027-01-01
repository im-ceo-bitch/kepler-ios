import SwiftUI

extension View {
    /// Apply to an icon-only Button. The platform owns its material,
    /// contrast, hit feedback and accessibility appearance.
    func iumrahCircularGlassButton() -> some View {
        modifier(IumrahCircularGlassButton())
    }
}

private struct IumrahCircularGlassButton: ViewModifier {
    func body(content: Content) -> some View {
        Group {
            if #available(iOS 26.0, macCatalyst 26.0, *) {
                content.buttonStyle(.glass)
            } else {
                content.buttonStyle(.bordered)
            }
        }
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .frame(minWidth: IumrahFoundation.Size.minimumTapTarget,
               minHeight: IumrahFoundation.Size.minimumTapTarget)
    }
}
