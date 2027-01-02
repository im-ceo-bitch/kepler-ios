import MetalKit

/// A single device, immutable state objects and a read-only buffer. Pipeline
/// initialization and disk I/O must not block the initial SwiftUI presentation.
final class VoicePipeline: @unchecked Sendable {
    enum Failure: Error { case queue, cloud, shader }
    static let count = 8_500
    static let shared = Task.detached(priority: .userInitiated) { () -> VoicePipeline? in
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        return try? VoicePipeline(device: device)
    }

    let device: MTLDevice
    let queue: MTLCommandQueue
    let seeds: MTLBuffer
    let points: MTLRenderPipelineState
    let finish: MTLRenderPipelineState

    init(device: MTLDevice) throws {
        self.device = device
        guard let queue = device.makeCommandQueue() else { throw Failure.queue }
        self.queue = queue
        guard let url = Bundle.module.url(forResource: "Cloud", withExtension: "bin"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count == Self.count * 48,
              let seeds = data.withUnsafeBytes({ (bytes: UnsafeRawBufferPointer) -> MTLBuffer? in
                  guard let address = bytes.baseAddress else { return nil }
                  return device.makeBuffer(bytes: address, length: bytes.count, options: .storageModeShared)
              }) else { throw Failure.cloud }
        self.seeds = seeds
        let library = try device.makeDefaultLibrary(bundle: .module)
        func pipeline(_ vertex: String, _ fragment: String, _ additive: Bool) throws -> MTLRenderPipelineState {
            let info = MTLRenderPipelineDescriptor()
            guard let v = library.makeFunction(name: vertex), let f = library.makeFunction(name: fragment)
            else { throw Failure.shader }
            info.vertexFunction = v
            info.fragmentFunction = f
            let color = info.colorAttachments[0]!
            color.pixelFormat = additive ? .rgba16Float : .bgra8Unorm
            color.isBlendingEnabled = additive
            if additive {
                color.sourceRGBBlendFactor = .one
                color.destinationRGBBlendFactor = .one
            }
            return try device.makeRenderPipelineState(descriptor: info)
        }
        points = try pipeline("voiceParticle", "voiceLight", true)
        finish = try pipeline("voiceTriangle", "voiceFinish", false)
    }
}

@MainActor
final class VoiceRenderer {
    enum Draw { case submitted, skipped, failed }
    private let pipeline: VoicePipeline
    private var texture: MTLTexture?
    private let slots = DispatchSemaphore(value: 2)
    var deviceFailure: (() -> Void)?

    init(pipeline: VoicePipeline) { self.pipeline = pipeline }

    convenience init(device: MTLDevice) throws {
        try self.init(pipeline: VoicePipeline(device: device))
    }

    func releaseTarget() { texture = nil }

    func draw(_ view: MTKView, uniforms: inout [SIMD4<Float>]) -> Draw {
        guard uniforms.count == 22 else { return .failed }
        guard slots.wait(timeout: .now()) == .success else { return .skipped }
        var submitted = false
        defer { if !submitted { slots.signal() } }
        guard let drawable = view.currentDrawable else { return .skipped }
        guard let command = pipeline.queue.makeCommandBuffer() else { return .failed }
        let w = drawable.texture.width, h = drawable.texture.height
        if texture?.width != w || texture?.height != h {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                                                                width: w, height: h, mipmapped: false)
            desc.storageMode = .private
            desc.usage = [.shaderRead, .renderTarget]
            texture = pipeline.device.makeTexture(descriptor: desc)
        }
        guard let texture else { return .failed }
        uniforms[1] = SIMD4(Float(w), Float(h), 0, 0)
        let pass = MTLRenderPassDescriptor()
        let attachment = pass.colorAttachments[0]!
        attachment.texture = texture
        attachment.loadAction = .clear
        attachment.clearColor = MTLClearColorMake(0, 0, 0, 0)
        attachment.storeAction = .store
        guard let first = command.makeRenderCommandEncoder(descriptor: pass) else { return .failed }
        first.setRenderPipelineState(pipeline.points)
        uniforms.withUnsafeBytes { first.setVertexBytes($0.baseAddress!, length: $0.count, index: 0) }
        first.setVertexBuffer(pipeline.seeds, offset: 0, index: 1)
        first.drawPrimitives(type: .point, vertexStart: 0, vertexCount: VoicePipeline.count)
        first.endEncoding()
        attachment.texture = drawable.texture
        attachment.loadAction = .dontCare
        guard let second = command.makeRenderCommandEncoder(descriptor: pass) else { return .failed }
        second.setRenderPipelineState(pipeline.finish)
        second.setFragmentTexture(texture, index: 0)
        uniforms.withUnsafeBytes { second.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        second.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        second.endEncoding()
        command.present(drawable)
        command.addCompletedHandler { [weak self, slots] buffer in
            slots.signal()
            guard buffer.status == .error else { return }
            DispatchQueue.main.async { [weak self] in self?.deviceFailure?() }
        }
        submitted = true
        command.commit()
        return .submitted
    }
}
