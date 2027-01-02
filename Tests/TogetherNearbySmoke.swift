import Foundation

@main
enum TogetherNearbySmoke {
    static func main() throws {
        var count = 0
        func check(_ value: Bool, _ expected: String) {
            if !value { fatalError(expected) }
            count += 1
        }
        let ble = Data(("ble:" + UUID().uuidString).utf8).base64EncodedString()
        let uwb = Data([0, 1, 2, 3]).base64EncodedString()
        let offer = TogetherRadioOffer(ble: ble, uwb: uwb)
        let fallback = TogetherRadioOffer(ble: ble, uwb: nil)
        let huge = TogetherRadioOffer(ble: ble, uwb: Data(repeating: 11, count: 9_002).base64EncodedString())
        check(TogetherRadioOffer.parse(try offer.wire()) == offer, "Bilateral UWB + Bluetooth offer")
        check(TogetherRadioOffer.parse(try fallback.wire()) == fallback, "Bluetooth-only offer")
        check(TogetherRadioOffer.parse(try huge.wire()) == fallback, "Oversized UWB token should fall back")
        check(TogetherRadioOffer.parse(String(repeating: "a", count: 12_001)) == nil, "Maximum wire length")
        check(TogetherRadioOffer.parse(Data(#"{"ble":"aGVsbG8="}"#.utf8).base64EncodedString()) == nil, "Invalid UUID")
        check(TogetherRadioOffer.parse("#") == nil, "Invalid base64")

        let now = Date(timeIntervalSince1970: 100_000.875)
        func read(age: Double = 0, distance: Float? = 1, vector: SIMD3<Float>? = SIMD3(0, 0, -1),
                  lastHeard: Double = 0, rssi: Int? = -50, off: Bool = false) -> TogetherRadioReading {
            .current(now: now, measured: now.addingTimeInterval(-age), distance: distance, direction: vector,
                     heard: now.addingTimeInterval(-lastHeard), rssi: rssi, bluetoothOff: off)
        }
        check(read().bearing == .straight, "Straight ahead")
        check(read(vector: SIMD3(0, 0, 1)).bearing == .behind, "Behind")
        check(read(vector: SIMD3(1, 0, -1)).bearing == .right, "Right")
        check(read(vector: SIMD3(-1, 0, -1)).bearing == .left, "Left")
        check(read(distance: 0, vector: SIMD3(0, 1, 0), off: true) == .precise(meters: 0, heading: nil),
              "No horizontal heading for a vertical vector")
        check(read(vector: SIMD3(.nan, 1, 1)) == .precise(meters: 1, heading: nil), "No invalid heading")
        check(read(distance: .infinity) == .bluetooth(strength: 3), "Non-finite UWB distance")
        check(read(age: 2.5, rssi: -75) == .bluetooth(strength: 2), "Expired UWB to Bluetooth")
        check(read(distance: nil, rssi: -92) == .bluetooth(strength: 1), "Weak signal without invented meters")
        check(read(age: 2.5, lastHeard: 4) == .searching, "Both stale")
        check(read(age: -1, lastHeard: -1) == .searching, "Future measurements")
        check(read(distance: nil, off: true) == .unavailable, "Radios unavailable")
        check(read(distance: nil, rssi: 127) == .searching, "Invalid RSSI")
        let rotation = TogetherRadioReading.nearestRotation(from: -.pi + 0.1, to: .pi - 0.1)
        check(abs(rotation + .pi + 0.1) < 1e-8, "Use the short arc")
        let ms = now.timeIntervalSince1970 * 1000
        check(TogetherRadioReading.currentRequest(ms, now: now), "Fresh request")
        check(!TogetherRadioReading.currentRequest(ms - 120_000, now: now), "Expired request")
        check(!TogetherRadioReading.currentRequest(ms + 120_000, now: now), "Future request")
        check(!TogetherRadioReading.currentRequest(nil, now: now), "Missing request")
        print("PASS \(count) nearby consent, radio and token checks")
    }
}
