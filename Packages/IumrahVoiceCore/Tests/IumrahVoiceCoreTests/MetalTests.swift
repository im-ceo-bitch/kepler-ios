import MetalKit
import XCTest
@testable import IumrahVoiceCore

final class MetalTests: XCTestCase {
    @MainActor
    func testPipelineAndResources() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("Metal unavailable")
        }
        _ = try VoiceRenderer(device: device)
    }
}
