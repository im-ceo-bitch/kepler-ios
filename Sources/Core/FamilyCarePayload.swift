import Foundation

/// The sender writes their own message. No pilgrim identifiers, trip values,
/// session details or profile fields are accepted as context from the device.
struct FamilyCarePayload: Codable, Equatable, Sendable {
    let requestKey: String
    let language: String
    let name: String
    let contact: String
    let message: String
    let shareName: Bool
    let shareStatus: Bool
    let shareDates: Bool

    static let nameLimit = 60
    static let messageLimit = 600
    static let contactLimit = 180

    init?(requestKey: String, language: String, name: String, contact: String, message: String,
          shareName: Bool, shareStatus: Bool, shareDates: Bool) {
        guard requestKey.utf8.count == 64,
              requestKey.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              ["ru", "en", "ar", "tr", "id", "ms", "uz", "uz-cyrl"].contains(language),
              let name = Self.clean(name, limit: Self.nameLimit), !name.isEmpty,
              let contact = Self.contactValue(contact),
              let message = Self.clean(message, limit: Self.messageLimit, multiline: true), !message.isEmpty
        else { return nil }
        self.requestKey = requestKey
        self.language = language
        self.name = name
        self.contact = contact
        self.message = message
        self.shareName = shareName
        self.shareStatus = shareStatus
        self.shareDates = shareDates
    }

    static func clean(_ raw: String, limit: Int, multiline: Bool = false) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.unicodeScalars.count <= limit, text.unicodeScalars.allSatisfy({ scalar in
            if multiline && scalar == "\n" { return true }
            switch scalar.value {
            case 0...31, 127...159, 0x2028...0x202E, 0x2066...0x2069: return false
            default: return true
            }
        }) else { return nil }
        return text
    }

    static func contactValue(_ raw: String) -> String? {
        guard let text = clean(raw, limit: contactLimit) else { return nil }
        if text.isEmpty { return "" }
        if text.contains("@") {
            let email = text.precomposedStringWithCompatibilityMapping.lowercased()
            let parts = email.split(separator: "@", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, let dot = parts[1].lastIndex(of: "."),
                  dot != parts[1].startIndex, parts[1][parts[1].index(after: dot)...].utf16.count >= 2,
                  email.unicodeScalars.count <= contactLimit, email.utf16.count <= 254,
                  !email.contains(where: { $0.isWhitespace || "<>\"\\\u{feff}".contains($0) }) else { return nil }
            return email
        }
        var phone = ""
        for character in text where !character.isWhitespace && !"()-".contains(character) {
            if character == "+" { phone.append(character) }
            else if let digit = character.wholeNumberValue, (0...9).contains(digit),
                    character.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }) {
                phone.append(String(digit))
            } else { return nil }
        }
        let digits = phone.dropFirst()
        guard phone.first == "+", (8...15).contains(digits.utf8.count), digits.first != "0",
              digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return phone
    }
}
