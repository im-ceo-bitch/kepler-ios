import SwiftUI
import MetalKit
import Combine

/// Decorative square on the approved black field. The host presents the state
/// text, transcript, microphone indicator and accessible actions separately.
public struct IumrahVoiceCore: View {
    public let state: VoiceState
    public let audio: VoiceAudio
    public var isActive: Bool
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var pipeline: VoicePipeline?
    @State private var heat = ProcessInfo.processInfo.thermalState
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var failed = false

    public init(state: VoiceState, audio: VoiceAudio, isActive: Bool = true) {
        self.state = state
        self.audio = audio
        self.isActive = isActive
    }

    private var temperature: VoiceBudget.Heat {
        switch heat {
        case .nominal: return .cool
        case .fair: return .warm
        case .serious: return .hot
        case .critical: return .critical
        @unknown default: return .hot
        }
    }

    public var body: some View {
        let running = isActive && scene == .active && !reduced && temperature != .critical
        Group {
            if running, let pipeline, !failed {
                Surface(pipeline: pipeline, state: state, audio: audio,
                        lowPower: lowPower, heat: temperature, failure: { failed = true })
            } else {
                Image("VoiceStill", bundle: .module).resizable()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .receive(on: RunLoop.main)) { _ in heat = ProcessInfo.processInfo.thermalState }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: RunLoop.main)) { _ in lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .task(id: running) {
            guard running else { failed = false; return }
            guard pipeline == nil else { return }
            let ready = await VoicePipeline.shared.value
            guard !Task.isCancelled else { return }
            pipeline = ready
        }
    }
}

private struct Surface: UIViewRepresentable {
    let pipeline: VoicePipeline
    let state: VoiceState
    let audio: VoiceAudio
    let lowPower: Bool
    let heat: VoiceBudget.Heat
    let failure: () -> Void

    func makeUIView(context: Context) -> CoreView {
        CoreView(pipeline: pipeline)
    }

    func updateUIView(_ view: CoreView, context: Context) {
        view.configure(state, audio, lowPower: lowPower, heat: heat, failure: failure)
    }

    static func dismantleUIView(_ view: CoreView, coordinator: ()) {
        view.stop()
    }
}

private final class CoreView: MTKView {
    private var signal: VoiceAudio?
    private let renderer: VoiceRenderer
    private var motion = VoiceMotion()
    private var lowPower = false
    private var heat = VoiceBudget.Heat.cool
    private var unavailable = false

    init(pipeline: VoicePipeline) {
        renderer = VoiceRenderer(pipeline: pipeline)
        super.init(frame: .zero, device: pipeline.device)
        isPaused = true
        autoResizeDrawable = false
        enableSetNeedsDisplay = false
        isOpaque = false
        backgroundColor = .clear
        layer.isOpaque = false
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColorMake(0, 0, 0, 0)
        isAccessibilityElement = false
    }

    required init(coder: NSCoder) { fatalError("Use IumrahVoiceCore in SwiftUI") }

    func configure(_ state: VoiceState, _ audio: VoiceAudio, lowPower: Bool,
                   heat: VoiceBudget.Heat, failure: @escaping () -> Void) {
        motion.transition(to: state, newSource: signal !== audio)
        signal = audio
        self.lowPower = lowPower
        self.heat = heat
        renderer.deviceFailure = { [weak self] in
            guard let self, self.window != nil, !self.unavailable else { return }
            self.unavailable = true
            self.stop()
            failure()
        }
        updatePlayback()
    }

    func stop() {
        isPaused = true
        signal = nil
        renderer.deviceFailure = nil
        renderer.releaseTarget()
        motion.pause()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updatePlayback()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePlayback()
    }

    private func updatePlayback() {
        guard let screen = window?.windowScene?.screen, signal != nil, !unavailable,
              bounds.width > 0, bounds.height > 0 else {
            isPaused = true
            motion.pause()
            renderer.releaseTarget()
            return
        }
        let budget = VoiceBudget(state: motion.state, screenFPS: screen.maximumFramesPerSecond,
                                 lowPower: lowPower, heat: heat)
        let side = budget.extent(points: Double(min(bounds.width, bounds.height)), scale: Double(screen.scale))
        guard side > 0, budget.fps > 0 else { isPaused = true; return }
        let size = CGSize(width: CGFloat(side), height: CGFloat(side))
        if drawableSize != size { drawableSize = size }
        if preferredFramesPerSecond != budget.fps { preferredFramesPerSecond = budget.fps }
        if isPaused { isPaused = false }
    }

    override func draw(_ rect: CGRect) {
        guard !isPaused, window != nil, let signal else { return }
        let sample: SIMD4<Float>
        switch motion.state {
        case .listening: sample = signal.sample(.microphone)
        case .speaking: sample = signal.sample(.assistant)
        default: sample = .zero
        }
        motion.advance(now: CACurrentMediaTime(), input: sample)
        if case .failed = renderer.draw(self, uniforms: &motion.uniforms) {
            renderer.deviceFailure?()
        }
    }
}
