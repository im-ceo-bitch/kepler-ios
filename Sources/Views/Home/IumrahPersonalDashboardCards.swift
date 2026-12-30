import SwiftUI

/// Shared presentation components for the Home and Account roots.
struct IumrahDashboardCopy {
    let language: AppSettingsStore.Language
    func t(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahServiceLabels.text(language, ru, en, uz, cy)
    }
}

struct IumrahDashboardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in if pressed { IumrahHaptics.soft() } }
    }
}

struct IumrahDashboardIdentityCard: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let action: () -> Void

    var body: some View {
        let copy = IumrahDashboardCopy(language: settings.language)
        Button(action: action) {
            IumrahTravelRow(title: "iumrah ID",
                subtitle: copy.t("Ваша персональная карта паломника", "Your personal pilgrim card",
                                 "Shaxsiy ziyoratchi kartangiz", "Шахсий зиёратчи картангиз"),
                symbol: "qrcode.viewfinder")
                .padding(.horizontal, IumrahDesign.cardPadding)
                .iumrahSurface()
        }
        .buttonStyle(IumrahDashboardPressStyle())
        .accessibilityIdentifier("iumrah.dashboard.identity")
    }
}

struct IumrahDashboardEntryMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    func body(content: Content) -> some View {
        content.opacity(appeared || reduceMotion ? 1 : 0.86)
            .offset(y: appeared || reduceMotion ? 0 : 7)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.36)) { appeared = true } }
    }
}
