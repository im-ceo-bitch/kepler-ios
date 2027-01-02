#!/usr/bin/env python3
"""Portable tests of the actual voice signal processor. No Apple device or API mock."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
VOICE = ROOT / 'Sources/Intelligence/Voice'
SIGNAL = VOICE / 'VoiceIOSignal06.swift'
GRAPH = VOICE / 'VoiceIOGraph06.swift'
ADAPTER = VOICE / 'VoiceAudioIO06.swift'
SOURCE = ADAPTER.read_text() + GRAPH.read_text() + SIGNAL.read_text()

TEST = r"""
import Foundation

// A small queue exercises partial reads and wraparound, including the
// discontinuity case in which no transcript may be submitted.
let ring = VoiceInputRing06(capacity: 8)
func insert(_ a: [Float]) -> Bool {
    a.withUnsafeBufferPointer { ring.write($0.baseAddress!, count: $0.count) }
}
func take(_ maximum: Int, expect: Int) -> [Float] {
    var result = Array(repeating: Float.zero, count: maximum)
    let size = result.withUnsafeMutableBufferPointer { ring.drain(into: $0.baseAddress!, maximum: maximum) }
    precondition(size == expect)
    return Array(result.prefix(max(0, size)))
}
precondition(take(3, expect: 0).isEmpty)
precondition(insert([1,2,3,4,5,6]))
precondition(take(4, expect: 4) == [1,2,3,4])
precondition(insert([7,8,9,10,11,12]))
precondition(take(8, expect: 8) == [5,6,7,8,9,10,11,12])
precondition(insert([1,2,3,4,5,6,7]))
precondition(!insert([8,9]))
precondition(take(10, expect: -1).isEmpty)
print("PASS bounded mono PCM queue, wraparound, FIFO, overrun detection")

typealias Edge = VoiceActivity06.Edge
for rate: Double in [8_000, 16_000, 24_000, 44_100, 48_000, 96_000] {
    var vad = VoiceActivity06()
    let n = Int(rate / 100)
    let quiet = Array(repeating: Float.zero, count: n)
    let tone = (0..<n).map { Float(0.06 * sin(2 * Double.pi * 300 * Double($0) / rate)) }
    let low = tone.map { $0 / 5 }
    let buzz = tone.map { $0 / 40 }
    var click = quiet
    click[n/2] = 1
    var broken = quiet
    broken[0] = .nan
    broken[1] = .infinity
    func step(_ data: [Float], playing: Bool = false) -> Edge? {
        data.withUnsafeBufferPointer { vad.consume($0, rate: rate, playing: playing) }
    }
    func expectNone(_ data: [Float], _ loops: Int, playing: Bool = false) {
        for _ in 0..<loops { precondition(step(data, playing: playing) == nil) }
    }
    // No false silence events while waiting, or false onsets from quiet
    // acoustic residue, a single click or non-finite samples.
    expectNone(buzz, 1_300, playing: true)
    expectNone(low, 100, playing: true)
    expectNone(click, 1)
    expectNone(broken, 20)
    vad = VoiceActivity06()
    vad.listen(continuing: false)
    expectNone(quiet, 1199)
    precondition(step(quiet) == .silence)
    expectNone(quiet, 100)
    vad.listen(continuing: false)
    expectNone(tone, 4)
    precondition(step(tone) == .began)
    expectNone(tone, 100)
    expectNone(quiet, 94)
    precondition(step(quiet) == .ended)
    expectNone(quiet, 1_300)
    // The controller can switch from monitor to listen synchronously.
    // The VAD must carry the first syllable without a duplicate begin.
    vad.monitor()
    expectNone(tone, 7, playing: true)
    precondition(step(tone, playing: true) == .began)
    vad.listen(continuing: true)
    expectNone(tone, 20)
    expectNone(quiet, 94)
    precondition(step(quiet) == .ended)
    // Final recognition, cancellation and interruption clear the endpoint.
    vad.monitor()
    expectNone(quiet, 1_300)
    vad.listen(continuing: false)
    vad.recognized()
    expectNone(quiet, 94)
    precondition(step(quiet) == .ended)
    vad.monitor()
    expectNone(quiet, 100)
}
print("PASS VAD at 6 rates, 50/80 ms onset, 950 ms endpoint, 12 s silence, no late endpoint after monitor reset")

var play = VoicePlayout06()
precondition(!play.finished)
play.scheduled()
play.scheduled()
precondition(play.renderedFirstSample())
precondition(!play.renderedFirstSample())
play.end()
precondition(!play.finished)
play.played()
precondition(!play.finished)
play.played()
precondition(play.finished)
play = VoicePlayout06()
play.scheduled()
play.played()
precondition(!play.finished)
play.end()
precondition(play.finished)
play = VoicePlayout06()
play.end()
precondition(!play.finished)
print("PASS playback acknowledgements before/after seal, one onset, no empty success")
"""
for phrase in [
    "input.requiresOnDeviceRecognition = true", "recognizer.supportsOnDeviceRecognition",
    "SFSpeechRecognizer.requestAuthorization", "AVAudioApplication.requestRecordPermission()",
    "current.routeIsCurrent", "sessionID == ticket", "recognitionID == token", "speechID == token",
    "setVoiceProcessingEnabled(true)", "isVoiceProcessingEnabled", "AVAudioSinkNode",
    "allowBluetooth", ".dataPlayedBack", "mixer.installTap", "input.append", "audio.push(pcm, from: .microphone)",
    "audio.push(pcm, from: .assistant)", "writer.write(utterance)", "graph?.player.stop()",
    "mediaServicesWereResetNotification", "interruptionNotification", "routeChangeNotification",
    "UIApplication.didEnterBackgroundNotification", "UIApplication.willResignActiveNotification",
    "audio.reset()", "recognition?.cancel()", "AVAudioSession.RouteChangeReason.oldDeviceUnavailable"
]:
    assert phrase in SOURCE, phrase
for forbidden in ["AVAudioFile", "AVAudioRecorder", "URLSession", "FileManager", "UserDefaults", "UIPasteboard", "print(", "Logger("]:
    assert forbidden not in SOURCE, forbidden
with tempfile.TemporaryDirectory() as tmp:
    main = Path(tmp)/'main.swift'
    main.write_text(TEST)
    exe = Path(tmp)/'signal'
    subprocess.run(['swiftc','-frontend','-parse','-D','IUMRAH_AI_PILOT',ADAPTER,GRAPH,SIGNAL],check=True)
    subprocess.run(['swiftc','-swift-version','5','-D','IUMRAH_AI_PILOT','-warnings-as-errors',SIGNAL,main,'-o',exe],check=True)
    subprocess.run([exe],check=True)
print("PASS Swift parsing and source guards. Device audio, echo, Apple Speech and hardware timing require Apple SDK and an iPhone.")
