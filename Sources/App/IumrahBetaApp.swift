import UIKit

/// Keep the system tab bar and its accessibility behavior across appearances.
extension IumrahApp {
    static func configureTabBar() {
        if #available(iOS 26.0, *) {
            // Dynamic colors ensure the glass remains legible if the user
            // switches iOS / iumrah into dark appearance.
            let primary = UIColor { traits in
                traits.userInterfaceStyle == .dark ? .white : .black
            }
            let secondary = UIColor { traits in
                (traits.userInterfaceStyle == .dark ? UIColor.white : UIColor.black)
                    .withAlphaComponent(0.72)
            }
            let selection = UIColor { traits in
                (traits.userInterfaceStyle == .dark ? UIColor.white : UIColor.black)
                    .withAlphaComponent(0.50)
            }
            let appearance = UITabBarAppearance()
            // This tints the native selection indicator; the actual capsule,
            // blur, animations, and interactivity remain system-managed.
            appearance.selectionIndicatorTintColor = selection
            for items in [appearance.stackedLayoutAppearance,
                          appearance.inlineLayoutAppearance,
                          appearance.compactInlineLayoutAppearance] {
                items.normal.iconColor = secondary
                items.normal.titleTextAttributes = [.foregroundColor: secondary]
                items.selected.iconColor = primary
                items.selected.titleTextAttributes = [.foregroundColor: primary]
            }
            let bar = UITabBar.appearance()
            bar.standardAppearance = appearance
            bar.scrollEdgeAppearance = appearance
            bar.tintColor = primary
            bar.unselectedItemTintColor = secondary
        }
    }
}
