import SwiftUI
import NativeSplashKit

struct IumrahLaunchLink: Equatable {
    let id = UUID()
    let url: URL
}

/// One cold-launch blur reveal. Deep links, quick actions and returning scenes bypass it.
@MainActor
private enum IumrahLaunchGate {
    static var claimed = false
    static func claim() -> Bool {
        guard !claimed else { return false }
        claimed = true
        return true
    }
}

struct IumrahLaunchExperience<Content: View>: View {
    private let contentBuilder: (IumrahLaunchLink?) -> Content
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var quickActions = IumrahQuickActionCenter.shared
    @State private var contentMounted = false
    @State private var splashVisible = true
    @State private var hasStarted = false
    @State private var launchLink: IumrahLaunchLink?

    init(@ViewBuilder content: @escaping (IumrahLaunchLink?) -> Content) {
        contentBuilder = content
    }

    var body: some View {
        ZStack {
            if contentMounted {
                contentBuilder(launchLink)
                    .allowsHitTesting(!splashVisible)
                    .accessibilityHidden(splashVisible)
            } else {
                Color("LaunchBackground").ignoresSafeArea()
            }
            if splashVisible {
                IumrahSignatureLaunchLayer()
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1000)
                    .accessibilityHidden(true)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await finishColdLaunchIfNeeded()
        }
        .onOpenURL { url in receive(url) }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            if let url = activity.webpageURL { receive(url) }
        }
        .onChange(of: quickActions.pendingRequest, initial: true) { _, request in
            if request != nil && splashVisible { finish() }
        }
        .onChange(of: scenePhase) { _, phase in
            if hasStarted && phase != .active && splashVisible { finish() }
        }
    }

    @MainActor private func receive(_ url: URL) {
        launchLink = IumrahLaunchLink(url: url)
        if splashVisible { finish() }
    }

    @MainActor private func finish() {
        _ = IumrahLaunchGate.claim()
        hasStarted = true
        contentMounted = true
        splashVisible = false
    }

    @MainActor private func finishColdLaunchIfNeeded() async {
        guard !hasStarted else { return }
        guard IumrahLaunchGate.claim(), quickActions.pendingRequest == nil, launchLink == nil else {
            finish()
            return
        }
        hasStarted = true
        // Keep system permission prompts and onboarding behind the splash gate.
        // The package's original timing; never replay on foreground return.
        if !reduceMotion {
            do { try await Task.sleep(for: .seconds(SplashTiming.minimumDuration)) }
            catch { finish(); return }
        } else { await Task.yield() }
        guard !Task.isCancelled, scenePhase == .active, splashVisible else {
            finish()
            return
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: SplashTiming.exitDuration)) { finish() }
    }
}
