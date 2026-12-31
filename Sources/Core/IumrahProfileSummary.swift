import Foundation

/// Local formatting only. Avoid exposing private contact details on the root.
enum IumrahProfileSummary {
    static func name(_ profile: IumrahAccountProfile) -> String? {
        let display = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !display.isEmpty { return display }
        let full = [profile.firstName, profile.lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        return full.isEmpty ? nil : full
    }

    static func initials(_ name: String) -> String? {
        let words = name.split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first?.first else { return nil }
        let last = words.dropFirst().last.map { String($0.prefix(1)) } ?? ""
        return String((String(first) + last).uppercased().prefix(2))
    }

    static func contact(phone: String, email: String) -> String? {
        let digits = phone.filter(\.isNumber)
        if digits.count >= 7 {
            let prefix = digits.hasPrefix("998") && digits.count == 12 ? "+998 " : ""
            return prefix + "•• ••• •• " + digits.suffix(2)
        }
        let parts = email.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@")
        guard parts.count == 2, let first = parts.first?.first else { return nil }
        return String(first) + "•••@" + String(parts[1])
    }
}
