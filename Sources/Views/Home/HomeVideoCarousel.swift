import SwiftUI
import Combine

/// The story scrolls with Home. Watch opens the original uncropped frame.
struct HomeVideoCarousel: View {
    static let feedSpace = "iumrah.home.feed"
    let viewportHeight: CGFloat
    let topInset: CGFloat

    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.iumrahTabIsActive) private var tabActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var index = 0
    @State private var mounted = false
    @State private var inView = false
    @State private var showingFilm = false
    @State private var muted = true
    @State private var playOverride: Bool?
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var story: HomeStory { HomeStory.all[index] }
    private var playing: Bool { playOverride ?? (!reduceMotion && !voiceOver && !lowPower) }
    private var canPresent: Bool {
        HomeStoryPlayback(mounted: mounted, foreground: phase == .active, tabActive: tabActive,
                          visible: inView, covered: showingFilm || chrome.isSidebarOpen ||
                            chrome.isNotificationsPresented || chrome.isESIMPresented ||
                            chrome.isPrayerNotificationDestinationPresented).canPresent
    }

    var body: some View {
        VStack(spacing: 0) {
            caption
            controls
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.top, 20)
            StoryPosition(index: $index).frame(height: 44)
        }
        .padding(.top, topInset + 108)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, minHeight: HomeStoryPlayback.height(viewport: viewportHeight, topInset: topInset),
               alignment: .bottom)
        .background { backdrop }
        .overlay(alignment: .top) {
            IumrahPrimaryHeaderBrandRow()
                .environment(\.colorScheme, .dark)
                .padding(.top, topInset + 10)
        }
        .padding(.top, -topInset)
        .onGeometryChange(for: Bool.self) { proxy in
            HomeStoryPlayback.isVisible(frame: proxy.frame(in: .named(Self.feedSpace)), viewportHeight: viewportHeight)
        } action: { visible in
            inView = visible
        }
        .onAppear { mounted = true }
        .onDisappear { mounted = false }
        .onChange(of: canPresent) { _, enabled in
            if !enabled { muted = true }
        }
        .onChange(of: reduceMotion) { _, _ in playOverride = nil }
        .onChange(of: voiceOver) { _, _ in playOverride = nil }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            playOverride = nil
        }
        .fullScreenCover(isPresented: $showingFilm) { HomeStoryTheater(index: $index) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("iumrah.home.stories")
    }

    private var backdrop: some View {
        ZStack(alignment: .top) {
            StoryPager(index: $index, active: canPresent, playing: playing, muted: muted, fullScreen: false)
            LinearGradient(stops: [
                .init(color: .black.opacity(0.64), location: 0),
                .init(color: .clear, location: 0.31),
                .init(color: .clear, location: 0.40),
                .init(color: .black.opacity(0.73), location: 0.72),
                .init(color: .black.opacity(0.96), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
        }
        .clipped()
    }

    private var caption: some View {
        VStack(spacing: 9) {
            Text(story.title(settings.language))
                .font(IumrahType.display)
                .tracking(settings.language.isRightToLeft ? 0 : -0.7)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Text(story.subtitle(settings.language))
                .font(IumrahType.body)
                .foregroundStyle(.white.opacity(0.91))
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .shadow(color: .black.opacity(0.44), radius: 8, y: 2)
        .id(story.id)
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.21), value: index)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var controls: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) {
                watch
                HStack(spacing: 24) { playPause; sound }
            }
        } else {
            HStack(spacing: 12) { playPause; watch; sound }
                .frame(maxWidth: 372)
        }
    }

    private var watch: some View {
        Button {
            IumrahHaptics.soft()
            showingFilm = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "play.fill").font(.subheadline).accessibilityHidden(true)
                Text(HomeStoryLabel.watch.text(settings.language))
                    .font(IumrahType.button)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.black)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: IumrahDesign.controlHeight)
            .background(.white, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(StoryPressStyle())
        .accessibilityIdentifier("iumrah.home.stories.watch")
    }

    private var playPause: some View {
        StoryButton(icon: playing ? "pause.fill" : "play.fill", label: playing ? .pause : .play) {
            playOverride = !playing
        }
    }

    private var sound: some View {
        StoryButton(icon: muted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: muted ? .unmute : .mute) {
            muted.toggle()
            if !muted { playOverride = true }
        }
    }
}

private struct StoryPager: View {
    @Binding var index: Int
    let active: Bool
    let playing: Bool
    let muted: Bool
    let fullScreen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TabView(selection: $index) {
            ForEach(HomeStory.all.indices, id: \.self) { page in
                HomeStorySurface(resource: HomeStory.all[page].resource,
                                 active: active && page == index, playing: playing,
                                 muted: muted, fullScreen: fullScreen, reduceMotion: reduceMotion) {
                    guard active && playing && page == index else { return }
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.38)) {
                        index = HomeStoryPlayback.page(after: page, by: 1, count: HomeStory.all.count)
                    }
                }
                .tag(page)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(.black)
        .accessibilityHidden(true)
    }
}

private struct StoryPosition: View {
    @Binding var index: Int
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            ForEach(HomeStory.all.indices, id: \.self) { page in
                Capsule()
                    .fill(.white.opacity(page == index ? 1 : 0.42))
                    .frame(width: page == index ? 22 : 6, height: 6)
            }
        }
        .animation(reduceMotion ? nil : IumrahFoundation.Motion.change, value: index)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeStoryLabel.stories.text(settings.language))
        .accessibilityValue("\(index + 1) / \(HomeStory.all.count) · \(HomeStory.all[index].title(settings.language))")
        .accessibilityAdjustableAction { direction in
            let step: Int
            switch direction {
            case .increment: step = 1
            case .decrement: step = -1
            @unknown default: return
            }
            index = HomeStoryPlayback.page(after: index, by: step, count: HomeStory.all.count)
        }
    }
}

private struct StoryButton: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let icon: String
    let label: HomeStoryLabel
    let action: () -> Void

    var body: some View {
        Button {
            IumrahHaptics.selection()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Color(white: 0.18), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(StoryPressStyle())
        .accessibilityLabel(label.text(settings.language))
    }
}

private struct StoryPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : IumrahFoundation.Motion.press, value: configuration.isPressed)
    }
}

private struct HomeStoryTheater: View {
    @Binding var index: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var paused = false
    @State private var muted = false
    @State private var visible = false
    @State private var controlsVisible = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            StoryPager(index: $index, active: visible,
                       playing: !paused && phase == .active, muted: muted, fullScreen: true)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded {
                    withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.change) {
                        controlsVisible.toggle()
                    }
                })
            if controlsVisible || voiceOver || paused {
                VStack(spacing: 0) {
                    StoryButton(icon: "xmark", label: .close) { dismiss() }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Spacer()
                    HStack(spacing: 16) {
                        StoryButton(icon: "backward.end.fill", label: .previous) { step(-1) }
                        StoryButton(icon: paused ? "play.fill" : "pause.fill", label: paused ? .play : .pause) {
                            paused.toggle()
                        }
                        StoryButton(icon: "forward.end.fill", label: .next) { step(1) }
                        StoryButton(icon: muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                    label: muted ? .unmute : .mute) { muted.toggle() }
                    }
                    StoryPosition(index: $index).frame(height: 44)
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.top, 10)
                .transition(.opacity)
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
    }

    private func step(_ direction: Int) {
        withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.change) {
            index = HomeStoryPlayback.page(after: index, by: direction, count: HomeStory.all.count)
        }
    }
}
