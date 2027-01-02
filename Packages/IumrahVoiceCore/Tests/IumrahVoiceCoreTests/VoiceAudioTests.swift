import AVFAudio
import Foundation
import XCTest
@testable import IumrahVoiceCore

final class VoiceAudioTests: XCTestCase {
    func testLevelsAreSeparateAndBounded() {
        let audio = VoiceAudio()
        audio.push(level: 0.35, from: .microphone)
        audio.push(level: 3, from: .assistant)
        XCTAssertEqual(audio.sample(.microphone), SIMD4<Float>(0.35, 0, 0, 0))
        XCTAssertEqual(audio.sample(.assistant), SIMD4<Float>(1, 0, 0, 0))
        audio.push(level: .nan, from: .assistant)
        XCTAssertEqual(audio.sample(.assistant), .zero)
        audio.reset()
        XCTAssertEqual(audio.sample(.microphone), .zero)
    }

    func testStaleReadingExpires() {
        let audio = VoiceAudio()
        audio.push(level: 1, from: .assistant)
        XCTAssertEqual(audio.sample(.assistant).x, 1)
        Thread.sleep(forTimeInterval: 0.15)
        XCTAssertEqual(audio.sample(.assistant), .zero)
    }

    func testBandSeparationAndFiniteInput() throws {
        let audio = VoiceAudio()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2_400))
        buffer.frameLength = buffer.frameCapacity
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        for (frequency, channel) in [(180.0, 1), (650.0, 2), (3_400.0, 3)] {
            audio.reset()
            for i in 0..<Int(buffer.frameLength) {
                samples[i] = Float(0.08 * sin(2 * Double.pi * frequency * Double(i) / 48_000))
            }
            audio.push(buffer, from: .assistant)
            let sample = audio.sample(.assistant)
            XCTAssertEqual(sample.x, 0.291, accuracy: 0.004)
            for other in 1...3 where channel != other {
                XCTAssertGreaterThan(sample[channel], sample[other])
            }
        }
        audio.reset()
        for i in 0..<Int(buffer.frameLength) {
            samples[i] = i.isMultiple(of: 2) ? .infinity : .nan
        }
        audio.push(buffer, from: .microphone)
        XCTAssertEqual(audio.sample(.microphone), .zero)
    }

    func testPlanarAndInterleavedPCMRespectOppositeStereoPhases() throws {
        let audio = VoiceAudio()
        for interleaved in [false, true] {
            for kind in [AVAudioCommonFormat.pcmFormatInt16, .pcmFormatFloat32] {
                let format = try XCTUnwrap(AVAudioFormat(
                    commonFormat: kind, sampleRate: 24_000, channels: 2, interleaved: interleaved
                ))
                let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480))
                buffer.frameLength = buffer.frameCapacity
                for channel in 0..<2 {
                    let plane = interleaved ? 0 : channel
                    let sign: Float = channel == 0 ? 1 : -1
                    for i in 0..<480 {
                        let index = interleaved ? i * 2 + channel : i
                        let x = sign * Float(0.08 * sin(2 * Double.pi * 650 * Double(i) / 24_000))
                        if let data = buffer.floatChannelData { data[plane][index] = x }
                        if let data = buffer.int16ChannelData { data[plane][index] = Int16(x * 32_768) }
                    }
                }
                audio.reset()
                audio.push(buffer, from: .assistant)
                XCTAssertEqual(audio.sample(.assistant).x, 0.291, accuracy: 0.004)
                XCTAssertEqual(audio.sample(.microphone), .zero)
            }
        }
    }
}
