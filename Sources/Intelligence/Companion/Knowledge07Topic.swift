#if IUMRAH_AI_PILOT
import Foundation

/// Local references only. Matching text does not authorize reading a booking,
/// accept a link, or determine eligibility. Other questions retain their route.
enum Knowledge07Topic: String, CaseIterable, Identifiable, Hashable, Sendable {
    case prepare, documents, terms, itinerary, transfer, support, rituals, visa
    var id: String { rawValue }

    static func reference(in input: String) -> Self? {
        guard !input.isEmpty, input.utf8.count <= 6000 else { return nil }
        let normalized = input.precomposedStringWithCompatibilityMapping.lowercased()
        // Fold Arabic harakat, Turkish dotted İ and common Uzbek apostrophe forms.
        // Preserve Cyrillic letters, including й and ў.
        let skip = CharacterSet(charactersIn: "'‘’ʻʼ`ـ\u{0307}")
            .union(CharacterSet(charactersIn: "\u{064b}"..."\u{065f}"))
        let clean = String(String.UnicodeScalarView(normalized.unicodeScalars.filter { !skip.contains($0) }))
            .replacingOccurrences(of: "أ", with: "ا").replacingOccurrences(of: "إ", with: "ا")
        let words = clean.split { !$0.isLetter && !$0.isNumber }
        guard !words.isEmpty else { return nil }
        let tokens = Set(words.map(String.init))
        let phrase = " " + words.joined(separator: " ") + " "
        func any(_ options: [String]) -> Bool { !tokens.isDisjoint(with: options) }
        func contains(_ options: [String]) -> Bool { options.contains { phrase.contains(" " + $0 + " ") } }
        func starts(_ options: [String]) -> Bool {
            tokens.contains { word in options.contains { word.hasPrefix($0) } }
        }

        // Protect the travel planner, service conditions, wallet and Visa card.
        // “Include a visa in this quote” is a pricing question.
        if starts(["отел", "гостиниц", "бронир", "заброни", "пакет", "тариф", "ваучер", "предложени",
                   "подбер", "подбир", "подбери", "билет", "авиабилет", "рассчита", "стоимост", "включ", "добав", "оплат", "карт",
                   "hotel", "voucher", "package", "quotation", "quote", "pricing", "include", "payment",
                   "karta", "mehmonxona", "меҳмонхона", "paket", "hisobla", "ҳисобла",
                   "kirit", "кирит", "qosh", "қўш", "narx", "нарх", "otel", "fiyat", "ödeme",
                   "فندق", "الفندق", "باق", "الباق", "عرض", "العرض", "بطاق", "البطاق", "اضف",
                   "harga", "pesanan", "tempahan", "pakej", "bayar", "pembayaran", "penawaran", "tawaran"]) ||
            any(["card", "credit", "debit", "mastercard", "ticket", "tickets", "pay", "budget", "cost",
                 "price", "prices", "bundle", "flight", "flights", "рейс", "цена", "цену", "цены", "бронь",
                 "бюджет", "брон", "bron", "kart", "kredi", "uçuş", "rezervasyon", "dahil", "dâhil",
                 "kad", "kartu", "termasuk", "penerbangan", "tiket", "بسعر", "سعر", "شامل",
                 "يشمل", "يشملها", "فيزاكارد"]) ||
            contains(["с визой", "с визами", "with visa", "with a visa", "add visa", "add a visa",
                      "viza bilan", "виза билан", "vize dahil", "vize dâhil"]) { return nil }

        if any(["виза", "визу", "визе", "визы", "визой", "визах", "виз", "въезд", "въезда",
                "visa", "visas", "evisa", "evisas", "viza", "визаси", "визасиз", "визани",
                "تاشيرة", "التاشيرة", "تاشيرات", "التاشيرات", "للتاشيرة", "لتاشيرة",
                "vize", "vizesi", "vizeye", "vizesiz", "vizeyi", "vizesine"]) ||
            starts(["визов", "визаг", "визал", "визас", "визам", "vizas", "vizag", "vizani", "vizal", "vizam"]) ||
            contains(["entry requirements", "условия въезда", "kirish talablari", "кириш талаблари",
                      "شروط الدخول", "giriş koşulları", "persyaratan masuk", "syarat kemasukan"]) {
            return .visa
        }

        if any(["ихрам", "таваф", "сай", "микат", "ihram", "tawaf", "tavaf", "miqat", "mikat",
                "talbiyah", "talbiya", "ehrom", "эҳром", "tavof", "тавоф", "миқот", "miqot",
                "الاحرام", "احرام", "الطواف", "طواف", "السعي", "سعي", "الميقات", "ميقات", "المناسك",
                "ihrama", "ihramı", "tavafı", "manasik"]) ||
            starts(["ихрам", "таваф", "микат", "тальби", "эхром", "эҳром", "ehrom", "tavof", "тавоф"]) ||
            contains(["разрешение на умру", "разрешение для умры", "разрешения на умру", "разрешения для умры", "допуск на умру",
                      "обряды умры", "обряды умра", "правила умры", "порядок умры",
                      "совершить умру", "совершать умру", "этапы умры", "ритуалы умры",
                      "umrah permit", "umrah permits", "permit for umrah", "umrah rules", "umrah rites", "umrah rituals",
                      "perform umrah", "sai between", "umra amallari", "umra ruxsatnomasi", "umra uchun ruxsat",
                      "umra uchun ruxsatnoma", "umra qilish", "умра амаллари", "умра рухсатномаси",
                      "умра учун рухсат", "умра учун рухсатнома", "умра қилиш", "умрага рухсатнома", "umraga ruxsatnoma",
                      "تصريح عمرة", "تصريح العمرة",
                      "لتصريح العمرة", "مناسك العمرة", "اداء العمرة", "umre izni", "umre için izin", "umre ibadeti",
                      "umre nasıl yapılır", "izin umrah", "izin umroh", "ibadah umrah", "permit umrah", "cara umrah"]) {
            return .rituals
        }
        return nil
    }
}
#endif
