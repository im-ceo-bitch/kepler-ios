#if IUMRAH_AI_PILOT
import Foundation

/// A public catalog reference, never a quote, booking or arbitrary deep link.
struct IumrahAIHotel: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let city: String
    let stars: Int?
    let rating: Double?
    let reviewCount: Int?
    let coverPath: String?

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let id = try values.decode(String.self, forKey: .id)
        let city = try values.decode(String.self, forKey: .city)
        let name = try values.decode(String.self, forKey: .name)
        guard Self.validSegment(id), id != "team", id != "client",
              city == "Makkah" || city == "Madinah",
              !name.isEmpty, name.utf16.count <= 240,
              name == name.trimmingCharacters(in: .whitespacesAndNewlines),
              name.rangeOfCharacter(from: CharacterSet.controlCharacters.union(.newlines)) == nil else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: values, debugDescription: "Invalid hotel reference")
        }
        self.id = id
        self.name = name
        self.city = city

        let stars = try values.decodeIfPresent(Int.self, forKey: .stars)
        self.stars = stars.flatMap { (1...5).contains($0) ? $0 : nil }
        let count = try values.decodeIfPresent(Int.self, forKey: .reviewCount)
        reviewCount = count.flatMap { $0 > 0 ? $0 : nil }
        let score = try values.decodeIfPresent(Double.self, forKey: .rating)
        if let score, score.isFinite, score > 0, score <= 10, reviewCount != nil {
            rating = score
        } else {
            rating = nil
        }

        let prefix = "/api/catalog/hotels/\(id)/images/"
        if let path = try values.decodeIfPresent(String.self, forKey: .coverPath),
           path.hasPrefix(prefix), Self.validSegment(String(path.dropFirst(prefix.count))) {
            coverPath = path
        } else {
            coverPath = nil
        }
    }

    private static func validSegment(_ value: String) -> Bool {
        value.utf8.count <= 180 && !value.contains("..") &&
        value.range(of: #"\A[A-Za-z0-9_-][A-Za-z0-9_.~-]*\z"#, options: .regularExpression) != nil
    }
}
#endif
