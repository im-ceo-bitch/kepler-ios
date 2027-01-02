import XCTest
@testable import IumrahVoiceCore

final class VoiceMotionTests: XCTestCase {
    func testInterruptionClearsSpeechAndKeepsTheCurrentPose() {
        var motion = VoiceMotion()
        motion.transition(to: .speaking)
        for i in 0..<60 {
            motion.advance(now: Double(i) / 60, input: SIMD4(repeating: 0.6))
        }
        let pose = motion.uniforms[0]
        XCTAssertGreaterThan(motion.uniforms[2].x, 0.59)
        motion.transition(to: .listening)
        XCTAssertEqual(motion.uniforms[0], pose)
        XCTAssertTrue(motion.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
        motion.advance(now: 1, input: .zero)
        XCTAssertGreaterThan(motion.uniforms[0].y, 0)
        XCTAssertTrue(motion.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
        motion.pause()
        motion.advance(now: 7200, input: .zero)
        XCTAssertLessThan(motion.uniforms[0].x, 2)
    }

    func testResetOneStreamPreservesTheOther() {
        let audio = VoiceAudio()
        audio.push(level: 0.5, from: .microphone)
        audio.push(level: 0.2, from: .assistant)
        audio.reset(.assistant)
        XCTAssertEqual(audio.sample(.assistant), .zero)
        XCTAssertEqual(audio.sample(.microphone).x, 0.5)
    }
}
