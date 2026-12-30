import SwiftUI
import UIKit

@main
struct IumrahApp: App {
    @UIApplicationDelegateAdaptor(IumrahAppDelegate.self) private var appDelegate
    @StateObject private var chrome = AppChromeStore()

    init() {
        // Keychain may survive an uninstall. Establish the installation boundary
        // before RootView creates BookingStore / IumrahAccountStore so stale
        // sessions can never be loaded into memory after a reinstall.
        AppInstallationLifecycle.prepare()
        Self.configureTabBar()
    }

    var body: some Scene {
        WindowGroup {
            IumrahLaunchExperience { link in
                RootView(chrome: chrome, launchLink: link)
                    .background { IumrahPlatformWindowConfiguration() }
            }
        }
        .commands {
            IumrahNavigationCommands(chrome: chrome)
        }
    }
}
