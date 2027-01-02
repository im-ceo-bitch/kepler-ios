#if IUMRAH_AI_PILOT
import Foundation

struct AIGrant: Codable, Sendable {
    let token: String
    let expiresAt: Int
    var valid: Bool {
        token.utf8.count == 43 && token.utf8.allSatisfy { byte in
            (65...90).contains(byte) || (97...122).contains(byte) ||
            (48...57).contains(byte) || byte == 45 || byte == 95
        } && Date().timeIntervalSince1970 + 2 < Double(expiresAt)
    }
}

struct AITurnRequest: Encodable, Sendable {
    static func textIssue(_ text: String) -> String? {
        guard text.utf8.count <= 6000 else { return "invalid" }
        for scalar in text.unicodeScalars where scalar.properties.generalCategory == .control {
            if ![9, 10, 13].contains(scalar.value) { return "invalid_chars" }
        }
        return nil
    }
    // A streamed reply may be 64 KB, but a context message may be only
    // 6000 UTF-8 bytes. Preserve the opening and final clarification without
    // splitting grapheme clusters or dropping the entire preceding exchange.
    static func excerpt(_ source: String) -> String {
        guard source.utf8.count > 6000 else { return source }
        var left = source.startIndex, right = source.endIndex
        let leading = source.utf8.index(left, offsetBy: 2980)
        let trailing = source.utf8.index(right, offsetBy: -2980)
        while left < leading {
            let next = source.index(after: left)
            if next > leading { break }
            left = next
        }
        while right > trailing {
            let previous = source.index(before: right)
            if previous < trailing { break }
            right = previous
        }
        return String(source[..<left]) + "\n[…]\n" + String(source[right...])
    }
    struct Message: Encodable, Sendable {
        let role: String
        let text: String
    }
    let v = 1
    let runId: String
    let locale: String
    let mode: String
    let city: String?
    let messages: [Message]
    var travel: AIJourneyInput? = nil
    // Routing metadata never enters the model input or the JSON schema.
    var voiceRevision: Int? = nil
    private enum CodingKeys: String, CodingKey {
        case v, runId, locale, mode, city, messages, travel
    }
}

// Use open coding keys when checking a closed schema. A normal Codable enum
// silently hides unknown keys, including a supplied URL or booking identifier.
private struct AIWireKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }

    static func require(_ expected: Set<String>, in decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Self.self)
        guard Set(values.allKeys.map(\.stringValue)) == expected else { throw AIFailure("incomplete") }
    }
}

/// A hint for a local button. Only the user can activate it, and the app
/// resolves the destination against the current account and draft at tap time.
struct AISuggestedAction: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case review, edit, trips, care
    }
    let v: Int
    let kind: Kind
}

extension AISuggestedAction {
    init(from decoder: Decoder) throws {
        try AIWireKey.require(["v", "kind"], in: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        v = try values.decode(Int.self, forKey: .v)
        guard v == 1 else { throw AIFailure("incomplete") }
        kind = try values.decode(Kind.self, forKey: .kind)
    }
}

struct AIWireEvent: Decodable, Sendable {
    let v: Int
    let runId: String
    let seq: Int
    let type: String
    let text: String?
    let code: String?
    let hotels: [IumrahAIHotel]?
    var travel: AIJourneyResult? = nil
    var action: AISuggestedAction? = nil
}

extension AIWireEvent {
    private enum Field: String, CodingKey {
        case v, runId, seq, type, text, code, hotels, travel, action
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Field.self)
        v = try values.decode(Int.self, forKey: .v)
        runId = try values.decode(String.self, forKey: .runId)
        seq = try values.decode(Int.self, forKey: .seq)
        type = try values.decode(String.self, forKey: .type)
        // A v1 event has exactly one shape. decodeIfPresent alone treats a
        // foreign null as an absent property and ignores unknown fields.
        var fields: Set<String> = ["v", "runId", "seq", "type"]
        switch type {
        case "start", "search", "done": break
        case "action", "travel", "hotels": fields.insert(type)
        case "delta": fields.insert("text")
        case "error": fields.insert("code")
        default: throw AIFailure("incomplete")
        }
        try AIWireKey.require(fields, in: decoder)
        if type == "action" {
            action = try values.decode(AISuggestedAction.self, forKey: .action)
        }
        text = try values.decodeIfPresent(String.self, forKey: .text)
        code = try values.decodeIfPresent(String.self, forKey: .code)
        hotels = try values.decodeIfPresent([IumrahAIHotel].self, forKey: .hotels)
        travel = try values.decodeIfPresent(AIJourneyResult.self, forKey: .travel)
    }
}

struct AIFailure: Error, Sendable {
    let code: String
    init(_ code: String) { self.code = code }

    /// An error from the wire may enter the local archive. Keep only stable
    /// public codes, never an arbitrary upstream message or request detail.
    static func stream(_ code: String?) -> AIFailure {
        guard let code else { return AIFailure("unavailable") }
        switch code {
        case "unpaired", "cancelled", "limit", "timeout", "provider_off", "provider_error",
             "voice_changed", "voice_off", "private_input", "catalogue_error", "incomplete",
             "unavailable", "invalid", "disabled", "conflict", "expired", "changed":
            return AIFailure(code)
        default: return AIFailure("unavailable")
        }
    }
}

struct AIStreamCursor {
    let run: String
    private let expectedCity: String?
    private(set) var next = 1
    private(set) var ended = false
    private var searching = false
    private var content = false
    private var planning = false
    private let allowActions: Bool
    private var suggesting = false
    private let expectedQuery: AIJourneyQuery?
    private let prior: AIJourneyFields?
    private var length = 0
    init(_ id: String, expectedCity: String? = nil, expectedQuery: AIJourneyQuery? = nil,
         priorContext: String? = nil, allowActions: Bool = false) {
        prior = priorContext.flatMap { try? JSONDecoder().decode(AIJourneyFields.self, from: Data($0.utf8)) }
        self.expectedQuery = expectedQuery
        run = id
        self.expectedCity = expectedCity
        self.allowActions = allowActions && expectedCity == nil && expectedQuery == nil
    }
    mutating func consume(_ e: AIWireEvent) throws {
        guard !ended, e.v == 1, e.runId == run, e.seq == next, next <= 4100,
              (next == 1) == (e.type == "start"),
              (e.type == "hotels") == (e.hotels != nil),
              (e.type == "travel") == (e.travel != nil),
              (e.type == "action") == (e.action != nil),
              (e.type == "delta") == (e.text != nil),
              (e.type == "error") == (e.code != nil)
        else { throw AIFailure("incomplete") }
        switch e.type {
        case "start": break
        case "search" where !searching && !content && !planning && !suggesting && length == 0: searching = true
        case "action" where allowActions && searching && next == 3:
            guard e.action?.v == 1 else { throw AIFailure("incomplete") }
            searching = false
            suggesting = true
        case "travel" where searching && expectedCity == nil:
            guard let result = e.travel, let fields = result.fields else { throw AIFailure("incomplete") }
            if let prior, fields.draftId == prior.draftId {
                guard result.forkedFromRevision == nil, prior.valid, fields.revision == prior.revision + 1 else { throw AIFailure("incomplete") }
            } else {
                // A prior snapshot may have advanced after a lost response. Replaying it
                // can open a new branch without overwriting a newer server selection.
                guard fields.revision == 1 else { throw AIFailure("incomplete") }
                if let fork = result.forkedFromRevision {
                    guard let prior, prior.valid, prior.revision == fork else { throw AIFailure("incomplete") }
                } else if expectedQuery != nil && prior != nil {
                    throw AIFailure("incomplete")
                }
            }
            if let expectedQuery {
                guard expectedQuery.isValid(), fields.matches(expectedQuery) else { throw AIFailure("incomplete") }
            }
            searching = false
            planning = true
        case "hotels" where searching && expectedQuery == nil:
            guard let hotels = e.hotels, hotels.count <= 3,
                  Set(hotels.map(\.id)).count == hotels.count,
                  Set(hotels.map(\.city)).count <= 1,
                  hotels.allSatisfy({ expectedCity == nil || $0.city == expectedCity })
            else { throw AIFailure("incomplete") }
            searching = false
            content = true
        case "delta" where !searching && expectedCity == nil && (expectedQuery == nil || planning):
            guard let text = e.text, !text.isEmpty, !text.unicodeScalars.contains(where: {
                $0.properties.generalCategory == .control && ![9, 10, 13].contains($0.value)
            }) else { throw AIFailure("incomplete") }
            if suggesting {
                // Exactly one short localized explanation must precede done.
                guard next == 4, text.utf8.count <= 1024,
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
                else { throw AIFailure("incomplete") }
            }
            length += text.utf8.count
            guard length <= 64000 else { throw AIFailure("incomplete") }
            content = content || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case "error": throw AIFailure.stream(e.code)
        case "done" where !searching && content: ended = true
        default: throw AIFailure("incomplete")
        }
        next += 1
    }
}

#endif
