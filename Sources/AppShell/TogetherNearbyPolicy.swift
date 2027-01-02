import Foundation

/// Only these two ephemeral values cross the network. Neither the device name,
/// coordinates, nor the measured distance and heading are part of an offer.
struct TogetherRadioOffer: Codable, Equatable {
    let ble: String
    let uwb: String?

    func wire() throws -> String {
        let data = try JSONEncoder().encode(self)
        let encoded = data.base64EncodedString()
        // Use BLE alone when an OS version produces a larger discovery token.
        if uwb != nil && encoded.utf8.count > 12_000 {
            return try TogetherRadioOffer(ble: ble, uwb: nil).wire()
        }
        guard Self.parse(encoded) == self else { throw CocoaError(.coderInvalidValue) }
        return encoded
    }

    static func parse(_ input: String) -> Self? {
        guard input.utf8.count <= 12_000, let data = Data(base64Encoded: input),
              let decoded = try? JSONDecoder().decode(Self.self, from: data),
              let bytes = Data(base64Encoded: decoded.ble), bytes.count == 40,
              let uuid = String(data: bytes, encoding: .utf8), uuid.hasPrefix("ble:"),
              UUID(uuidString: String(uuid.dropFirst(4))) != nil else { return nil }
        if let peer = decoded.uwb {
            guard let archive = Data(base64Encoded: peer), !archive.isEmpty,
                  archive.count <= 9_000 else { return nil }
        }
        return decoded
    }
}

enum TogetherRadioReading: Equatable {
    case waiting, searching, unavailable
    case bluetooth(strength: Int)
    case precise(meters: Double, heading: Double?)

    enum Bearing { case left, right, straight, behind }

    var found: Bool {
        switch self {
        case .bluetooth, .precise: return true
        default: return false
        }
    }

    var bearing: Bearing? {
        guard case let .precise(_, angle?) = self else { return nil }
        if abs(angle) <= .pi / 10 { return .straight }
        if abs(angle) >= .pi * 0.75 { return .behind }
        return angle < 0 ? .left : .right
    }

    static func current(now: Date, measured: Date?, distance: Float?, direction: SIMD3<Float>?,
                        heard: Date?, rssi: Int?, bluetoothOff: Bool) -> Self {
        if let measured, (0..<2.5).contains(now.timeIntervalSince(measured)),
           let distance, distance.isFinite, distance >= 0 {
            var angle: Double?
            if let v = direction, v.x.isFinite, v.y.isFinite, v.z.isFinite,
               hypot(Double(v.x), Double(v.z)) > 0.15 {
                angle = atan2(Double(v.x), -Double(v.z))
            }
            return .precise(meters: Double(distance), heading: angle)
        }
        if bluetoothOff { return .unavailable }
        guard let heard, (0..<4.0).contains(now.timeIntervalSince(heard)),
              let rssi, (-110 ... -1).contains(rssi) else { return .searching }
        return .bluetooth(strength: rssi >= -60 ? 3 : rssi >= -80 ? 2 : 1)
    }

    /// Use the short arc even when crossing the ±π seam.
    static func nearestRotation(from previous: Double, to angle: Double) -> Double {
        previous + atan2(sin(angle - previous), cos(angle - previous))
    }

    static func currentRequest(_ at: Double?, now: Date) -> Bool {
        guard let at, at.isFinite else { return false }
        return (-10..<120).contains(now.timeIntervalSince1970 - at / 1000)
    }
}
