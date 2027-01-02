#if IUMRAH_AI_PILOT
import Foundation

/// The API reports scores without their denominators. Keep the source score,
/// but never infer a scale, badge or rank from it.
enum AICatalogueOrder: String, CaseIterable {
    case source, stars, reviews, name

    static func choices(_ hotels: [IumrahAIHotel]) -> [Self] {
        allCases.filter {
            switch $0 {
            case .source: return true
            case .name: return Set(hotels.map(\.name)).count > 1
            case .stars: return Set(hotels.map(\.stars)).count > 1
            case .reviews: return Set(hotels.map(\.reviewCount)).count > 1
            }
        }
    }

    func apply(to hotels: [IumrahAIHotel], locale: Locale) -> [IumrahAIHotel] {
        guard self != .source else { return hotels }
        return hotels.enumerated().sorted { lhs, rhs in
            // Both metadata fields are strictly positive when supplied. Missing
            // measurements always come last and ties retain the catalogue order.
            let a = lhs.element, b = rhs.element
            switch self {
            case .source: break
            case .stars:
                if a.stars != b.stars { return (a.stars ?? 0) > (b.stars ?? 0) }
            case .reviews:
                if a.reviewCount != b.reviewCount { return (a.reviewCount ?? 0) > (b.reviewCount ?? 0) }
            case .name:
                let order = a.name.compare(b.name, options: [.caseInsensitive, .numeric], locale: locale)
                if order != .orderedSame { return order == .orderedAscending }
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }
}

/// Only catalogue media are valid, including when the renderer is called from
/// a package. Hotel-to-image identity is checked by the associated wire decoder.
enum AIStayMedia {
    static func checked(_ path: String?) -> String? {
        guard let path, path.utf8.count <= 400, !path.contains("..") else { return nil }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 7, parts[0].isEmpty, parts[1] == "api", parts[2] == "catalog",
              parts[3] == "hotels", parts[4] != "team", parts[4] != "client", parts[5] == "images",
              segment(parts[4]), segment(parts[6]) else { return nil }
        return path
    }

    private static func segment(_ value: Substring) -> Bool {
        guard let first = value.utf8.first, value.utf8.count <= 180, ordinary(first) else { return false }
        return value.utf8.allSatisfy { ordinary($0) || $0 == 46 || $0 == 126 }
    }

    private static func ordinary(_ byte: UInt8) -> Bool {
        switch byte {
        case 45, 48...57, 65...90, 95, 97...122: return true
        default: return false
        }
    }
}

struct AICatalogueText {
    let language: AppSettingsStore.Language
    var locale: Locale { Locale(identifier: language.localeIdentifier) }

    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String,
                   _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var compare: String { t("Сравнить", "Compare", "Solishtirish", "Солиштириш", "مقارنة", "Karşılaştır", "Bandingkan", "Bandingkan") }
    var cards: String { t("Карточки", "Cards", "Kartalar", "Карталар", "البطاقات", "Kartlar", "Kartu", "Kad") }
    var sort: String { t("Сортировка", "Sort", "Saralash", "Саралаш", "ترتيب", "Sırala", "Urutkan", "Isih") }
    var hotel: String { t("Отель", "Hotel", "Mehmonxona", "Меҳмонхона", "الفندق", "Otel", "Hotel", "Hotel") }
    var stars: String { t("Звёзды", "Stars", "Yulduzlar", "Юлдузлар", "النجوم", "Yıldız", "Bintang", "Bintang") }
    var rating: String { t("Оценка", "Rating", "Baho", "Баҳо", "التقييم", "Puan", "Nilai", "Skor") }
    var reviews: String { t("Отзывы", "Reviews", "Sharhlar", "Шарҳлар", "المراجعات", "Yorumlar", "Ulasan", "Ulasan") }
    var missing: String { t("Нет данных", "Not available", "Ma’lumot yo‘q", "Маълумот йўқ", "غير متوفر", "Bilgi yok", "Tidak tersedia", "Tiada maklumat") }
    var noMetrics: String { t("В каталоге пока нет данных о звёздах и отзывах.", "Star classifications and guest reviews are not yet available.", "Hozircha yulduzlar va sharhlar haqida ma’lumot yo‘q.", "Ҳозирча юлдузлар ва шарҳлар ҳақида маълумот йўқ.", "لا تتوفر حاليًا معلومات عن عدد النجوم أو آراء النزلاء.", "Henüz yıldız bilgisi veya misafir yorumu yok.", "Klasifikasi bintang dan ulasan tamu belum tersedia.", "Maklumat bintang dan ulasan tetamu belum tersedia.") }
    var scale: String { t("Шкала оценки в каталоге не указана.", "The catalogue does not specify the rating scale.", "Katalogda baholash mezoni ko‘rsatilmagan.", "Каталогда баҳолаш мезони кўрсатилмаган.", "لم يُحدَّد مقياس التقييم في الدليل.", "Katalogda puan ölçeği belirtilmemiş.", "Skala penilaian tidak tercantum dalam katalog.", "Skala penilaian tidak dinyatakan dalam katalog.") }

    func order(_ value: AICatalogueOrder) -> String {
        switch value {
        case .source: return t("Как в каталоге", "Catalogue order", "Katalog tartibi", "Каталог тартиби", "ترتيب الدليل", "Katalog sırası", "Urutan katalog", "Urutan katalog")
        case .stars: return t("Больше звёзд", "Most stars", "Ko‘p yulduzli", "Кўп юлдузли", "الأكثر نجومًا", "En çok yıldız", "Bintang terbanyak", "Bintang terbanyak")
        case .reviews: return t("Больше отзывов", "Most reviews", "Eng ko‘p sharh", "Энг кўп шарҳ", "الأكثر مراجعات", "En çok yorum", "Ulasan terbanyak", "Ulasan terbanyak")
        case .name: return t("По названию", "Name", "Nomi bo‘yicha", "Номи бўйича", "حسب الاسم", "Ada göre", "Nama", "Nama")
        }
    }

    func score(_ hotel: IumrahAIHotel) -> String? {
        guard let score = hotel.rating else { return nil }
        return score.formatted(.number.precision(.fractionLength(1...2)).locale(locale))
    }

    func count(_ number: Int) -> String { number.formatted(.number.locale(locale)) }

    func description(_ item: IumrahAIHotel, city: String) -> String {
        var pieces = [item.name, city]
        if let amount = item.stars { pieces.append(stars + ", " + count(amount)) }
        if let value = score(item) { pieces.append(rating + ", " + value) }
        if let number = item.reviewCount { pieces.append(reviews + ", " + count(number)) }
        return pieces.joined(separator: ". ")
    }
}
#endif
