import SwiftUI
import NativeSplashKit

/// Original blur reveal from NativeSplashKit; no header docking or sound.
struct IumrahSignatureLaunchLayer: View {
    var body: some View {
        NativeLaunchMark(logo: Image("HeaderWordmarkLight"), tint: .black,
                         background: .white, accessibilityLabel: "iumrah")
            .preferredColorScheme(.light)
            .allowsHitTesting(false)
    }
}
