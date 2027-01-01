import Foundation

extension FamilyObserverCopy {
    var summaryCompanions: String {
        text("Участники одной поездки", "Traveling together", "Birga safar qiluvchilar",
             "Бирга сафар қилувчилар", "المسافرون معًا", "Birlikte seyahat edenler",
             "Rekan perjalanan", "Rakan perjalanan")
    }

    var summaryReturnAirport: String {
        text("Аэропорт обратного вылета", "Return departure airport", "Qaytishdagi jo‘nash aeroporti",
             "Қайтишдаги жўнаш аэропорти", "مطار المغادرة للعودة", "Dönüşte kalkış havalimanı",
             "Bandara keberangkatan pulang", "Lapangan terbang berlepas pulang")
    }

    var summaryPriceNote: String {
        text("Показаны только открытые суммы. Для новой поездки цену рассчитаем заново.",
             "Only shared amounts are shown. A new trip gets its own price.",
             "Faqat ruxsat berilgan summalar ko‘rsatilgan. Yangi safar narxini qayta hisoblaymiz.",
             "Фақат рухсат берилган суммалар кўрсатилган. Янги сафар нархини қайта ҳисоблаймиз.",
             "تظهر المبالغ التي تمت مشاركتها فقط. نحسب سعر الرحلة الجديدة بشكل مستقل.",
             "Yalnızca paylaşılan tutarlar gösterilir. Yeni seyahatin fiyatı ayrıca hesaplanır.",
             "Hanya biaya yang dibagikan yang ditampilkan. Harga perjalanan baru dihitung ulang.",
             "Hanya amaun yang dikongsi dipaparkan. Harga perjalanan baharu dikira semula.")
    }

    var summaryTrain: String {
        text("Поезд «Харамайн»", "Haramain train", "Haramayn poyezdi", "Ҳарамайн поезди",
             "قطار الحرمين", "Haremeyn treni", "Kereta Haramain", "Kereta api Haramain")
    }

    var summaryVIPTransfer: String {
        text("VIP-трансфер", "VIP transfer", "VIP transfer", "VIP трансфер", "تنقّل VIP",
             "VIP transfer", "Antar jemput VIP", "Pengangkutan VIP")
    }

    func summaryService(_ code: String) -> String? {
        switch code {
        case "transfer": return L10n.text("step_transfer", language)
        case "haramain": return summaryTrain
        case "vip": return summaryVIPTransfer
        case "esim": return "eSIM"
        case "meals": return meals
        case "visa": return visa
        case "ziyaratMakkah": return makkahVisit
        case "ziyaratMadinah": return madinahVisit
        default: return nil
        }
    }

    func summaryFlightState(_ value: String?) -> String? {
        switch value {
        case "scheduled": return scheduleOnly
        case "boarding": return boarding
        case "enroute", "active", "departed", "inair", "approaching": return airborne
        case "delayed": return delayed
        case "landed", "arrived": return landed
        case "cancelled", "canceled": return cancelled
        case "diverted": return diverted
        case "expected": return expected
        default: return nil
        }
    }

    func summaryTime(_ date: Date, zone: TimeZone = .current) -> String {
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).hour().minute().timeZone(.specificName(.short))
        style.timeZone = zone
        style.locale = Locale(identifier: language.localeIdentifier)
        return date.formatted(style)
    }

    func summaryFlightTime(_ date: Date, airport: String?, observerZone: TimeZone = .current) -> String {
        guard let airport, let zone = FlightReferenceCatalog.timeZone(for: airport) else {
            return yourTime + " · " + summaryTime(date, zone: observerZone)
        }
        let local = summaryTime(date, zone: zone)
        guard zone.secondsFromGMT(for: date) != observerZone.secondsFromGMT(for: date) else { return local }
        return local + "\n" + yourTime + " · " + summaryTime(date, zone: observerZone)
    }

    func summaryUSD(_ cents: Int) -> String {
        let locale = Locale(identifier: language.localeIdentifier)
        return (Decimal(cents) / 100).formatted(.currency(code: "USD").locale(locale))
    }
}
