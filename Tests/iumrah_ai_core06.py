#!/usr/bin/env python3
"""Portable checks for the shipping signal path and particle resources.
Does not create an audio session, simulate a GPU or claim device timings.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib
import math
import struct
import subprocess

pkg = Path(__file__).resolve().parents[1] / "Packages" / "IumrahVoiceCore"
src = pkg / "Sources" / "IumrahVoiceCore"
resources = src / "Resources"
seeds = (resources / "Cloud.bin").read_bytes()
still = (resources / "VoiceStill.png").read_bytes()
assert hashlib.sha256(seeds).hexdigest() == 'd65c63ab8e195d4868484bdf98cd581ed436ecffde342d93ff9866266b3a78cc'
assert hashlib.sha256(still).hexdigest() == '5f1c3fea76a9cf5c51ba7adf4bf3d242c5a55f02391d44d11561d17b539a7b68'
assert struct.unpack_from(">II", still, 16) == (1080, 1080)
assert len(seeds) == 8_500 * 48
outer = 0
for row in struct.iter_unpack("<12f", seeds):
    assert all(math.isfinite(x) for x in row)
    x,y,z,theta,azimuth,luminance,size,radius,edge,age,pad0,pad1 = row
    assert abs(x*x + y*y + z*z - 1) < 1e-6
    assert .5 <= radius <= 1.1 and edge in (0, 1) and 0 <= age <= 1
    assert 0 < size <= 1.5 and 0 < luminance <= 1 and pad0 == pad1 == 0
    outer += int(edge)
assert outer == 1417
print("PASS Voice Core source hashes, 8,500 particle records, unit vectors, 1,417 outer points and still frame", flush=True)

shader = (src / "Shaders" / "Voice.metal").read_text()
renderer = (src / "VoiceRenderer.swift").read_text()
for entry in ("voiceParticle", "voiceLight", "voiceTriangle", "voiceFinish"):
    assert entry in shader and '"'+entry+'"' in renderer
assert "float4 levels[20]" in shader and "uniforms.count == 22" in renderer
assert "DispatchSemaphore(value: 2)" in renderer and "slots.wait(timeout: .now())" in renderer
assert "Task.detached" in renderer and "waitUntilCompleted" not in renderer
view = (src / "IumrahVoiceCore.swift").read_text()
assert "isActive && scene == .active && !reduced && temperature != .critical" in view
assert 'Image("VoiceStill", bundle: .module)' in view
assert "signal.sample(.microphone)" in view and "signal.sample(.assistant)" in view
assert ".accessibilityHidden(true)" in view
assert ".push(level:" not in view
assert ".releaseTarget()" in view and "view.stop()" in view
swift = sorted(src.glob("*.swift")) + sorted((pkg / "Tests").rglob("*.swift"))
subprocess.run(["swiftc","-frontend","-parse","-warnings-as-errors",*swift],check=True)
print("PASS Swift package parser and Metal symbol/layout source checks, no Apple SDK runtime", flush=True)

test = r"""
import Foundation
func close(_ x: Float, _ y: Float, tolerance: Float = 0.0001) {
    precondition(x.isFinite && abs(x - y) <= tolerance, "unexpected value \(x), expected \(y)")
}

var filter = VoiceSignal(reference: VoiceSignal.assistant)
for (frequency, band) in [(180.0, 1), (650.0, 2), (3400.0, 3)] {
    filter.reset()
    let response = filter.measure(rate: 48_000, channels: 2, frames: 2400, now: 1) { frame, channel in
        let x = 0.08 * sin(2 * Double.pi * frequency * Double(frame) / 48_000)
        return channel == 0 ? x : -x
    }
    close(response.x, 0.291, tolerance: 0.004)
    for i in 1...3 where i != band { precondition(response[band] > response[i]) }
}
precondition(filter.measure(rate: 48_000, channels: 2, frames: 16, now: 110_000_001) { _, _ in .nan } == .zero)
precondition(filter.measure(rate: 8_000, channels: 1, frames: 2, now: 110_000_002) { _, _ in .infinity } == .zero)
for rate in [-1.0, 0, .infinity, .nan, 400_000] {
    let result = filter.measure(rate: rate, channels: 1, frames: 80, now: 0) { _, _ in fatalError() }
    precondition(result == .zero)
}
var reads = 0
let bounded = filter.measure(rate: 16_000, channels: 2, frames: 65_536, now: 1) { i, _ in
    precondition(i >= 65_536 - 8_192)
    reads += 1
    return 42
}
precondition(reads == 16_384 && bounded.x == 1)
var mic = VoiceSignal(reference: VoiceSignal.microphone)
let quiet = mic.measure(rate: 44_100, channels: 1, frames: 1024, now: 1) { _, _ in 0.0001 }
precondition(quiet == .zero)
let level = mic.measure(rate: 44_100, channels: 1, frames: 1024, now: 2) { _, _ in 0.035 }
precondition(level.x > 0 && level.x < 1)
print("PASS shipping Swift PCM analysis, silence, stereo phase, speech bands, bad samples, sample-rate switch and bounded work")

func run(_ fps: Int) -> [SIMD4<Float>] {
    var m = VoiceMotion()
    m.transition(to: .speaking)
    m.advance(now: 0, input: .zero)
    for frame in 1...fps {
        let x: Float = frame <= fps / 2 ? 0.5 : (frame <= fps * 2 / 3 ? 0.85 : 0.2)
        m.advance(now: Double(frame) / Double(fps), input: SIMD4(x,x/4,x/2,x))
    }
    return m.uniforms
}
let baseline = run(60)
for fps in [30,120] {
    let frame = run(fps)
    precondition(frame.count == 22)
    for i in frame.indices {
        for k in 0..<4 { close(frame[i][k], baseline[i][k]) }
    }
}
var m = VoiceMotion()
m.transition(to: .listening)
m.advance(now: 0, input: SIMD4(1,.nan,.infinity,-1))
close(m.uniforms[2].x, 0.40)
precondition(m.uniforms[2].y == 0 && m.uniforms[2].z == 0 && m.uniforms[2].w == 0)
m.advance(now: 1.0 / 60.0, input: .zero)
close(m.uniforms[2].x, 0.34)
close(m.uniforms[3].x, 0.40)
m.transition(to: .speaking)
precondition(m.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
m.advance(now: 2.0 / 60.0, input: SIMD4(repeating: 0.75))
precondition(m.uniforms[2].x > 0)
m.transition(to: .listening)
precondition(m.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
m.advance(now: 10, input: .zero)
precondition(m.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
m.advance(now: 10.01, input: SIMD4(repeating: 0.9))
m.pause()
precondition(m.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
m.transition(to: .thinking)
for i in 0...120 { m.advance(now: Double(i) / 120, input: SIMD4(repeating: 1)) }
close(m.uniforms[0].z, 1)
precondition(m.uniforms.dropFirst(2).allSatisfy { $0 == .zero })
print("PASS shipping Swift envelope on 30/60/120 Hz timelines, zero input, attack, decay, speaker changes, pauses and interruption")

let base = VoiceBudget(state: .speaking, screenFPS: 60, lowPower: false, heat: .cool)
precondition(base.fps == 60 && base.extent(points: 320,scale: 2) == 640)
let high = VoiceBudget(state: .listening, screenFPS: 120, lowPower: false, heat: .cool)
precondition(high.fps == 120 && high.extent(points: 450, scale: 3) == 960)
precondition(high.extent(points: .infinity, scale: 1) == 0)
for phase in [VoiceState.idle, .thinking, .listening, .speaking] {
    precondition(VoiceBudget(state: phase, screenFPS: 120, lowPower: true, heat: .cool).fps == 30)
    precondition(VoiceBudget(state: phase, screenFPS: 120, lowPower: false, heat: .warm).fps == 60)
    precondition(VoiceBudget(state: phase, screenFPS: 120, lowPower: false, heat: .hot).fps == 30)
    precondition(VoiceBudget(state: phase, screenFPS: 120, lowPower: false, heat: .critical).fps == 0)
}
print("PASS adaptive frame budget and drawable limits, no GPU or physical FPS measurement")
"""
with TemporaryDirectory() as tmp:
    runner = Path(tmp) / "main.swift"
    binary = Path(tmp) / "voice-core-tests"
    runner.write_text(test)
    subprocess.run(["swiftc","-swift-version","5","-warnings-as-errors",src/"VoiceMotion.swift",src/"VoiceSignal.swift",runner,"-o",binary],check=True)
    subprocess.run([binary],check=True)
