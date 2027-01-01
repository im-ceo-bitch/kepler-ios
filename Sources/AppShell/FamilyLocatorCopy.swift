import Foundation

extension FamilyObserverCopy {
    var locatorAll: String {
        text("Все", "All", "Barchasi", "Барчаси", "الكل", "Tümü", "Semua", "Semua")
    }

    func locatorLayer(_ value: FamilyLocatorMapLayer) -> String {
        switch value {
        case .position:
            return text("Местоположение", "Location", "Joylashuv", "Жойлашув", "الموقع", "Konum", "Lokasi", "Lokasi")
        case .plan:
            return text("План поездки", "Trip plan", "Safar rejasi", "Сафар режаси", "خطة الرحلة", "Seyahat planı", "Rencana perjalanan", "Pelan perjalanan")
        case .history:
            return text("История", "History", "Tarix", "Тарих", "السجل", "Geçmiş", "Riwayat", "Sejarah")
        }
    }

    func locatorStatus(_ value: FamilyLocatorMapStatus) -> String {
        switch value {
        case .closed:
            return text("Геопозиция закрыта", "Location is private", "Joylashuv yopiq", "Жойлашув ёпиқ", "الموقع خاص", "Konum gizli", "Lokasi bersifat pribadi", "Lokasi peribadi")
        case .paused:
            return text("Передача на паузе", "Sharing paused", "Ulashish to‘xtatilgan", "Улашиш тўхтатилган", "المشاركة متوقفة مؤقتًا", "Paylaşım duraklatıldı", "Berbagi dijeda", "Perkongsian dijeda")
        case .unavailable:
            return text("Пока нет данных", "No location yet", "Hali ma’lumot yo‘q", "Ҳали маълумот йўқ", "لا توجد بيانات بعد", "Henüz konum yok", "Belum ada lokasi", "Belum ada lokasi")
        case .recent:
            return text("Обновлено", "Updated", "Yangilandi", "Янгиланди", "تم التحديث", "Güncellendi", "Diperbarui", "Dikemas kini")
        case .stale:
            return text("Данные устарели", "Out of date", "Ma’lumot eskirgan", "Маълумот эскирган", "بيانات قديمة", "Güncel değil", "Data lama", "Data lapuk")
        }
    }

    var locatorAccessEnded: String {
        text("Доступ к поездке закрыт", "Trip access has ended", "Safarga kirish yopildi", "Сафарга кириш ёпилди",
             "انتهى الوصول إلى الرحلة", "Seyahate erişim sona erdi", "Akses perjalanan berakhir", "Akses perjalanan tamat")
    }
    var locatorCenter: String {
        text("Показать на карте", "Show on map", "Xaritada ko‘rsatish", "Харитада кўрсатиш",
             "عرض على الخريطة", "Haritada göster", "Lihat di peta", "Tunjukkan pada peta")
    }
    var locatorSharingUntil: String {
        text("Передача до", "Sharing until", "Ulashish muddati", "Улашиш муддати", "مشاركة حتى",
             "Paylaşım bitişi", "Berbagi hingga", "Berkongsi hingga")
    }
    var locatorPhone: String {
        text("Позвонить", "Call", "Qo‘ng‘iroq qilish", "Қўнғироқ қилиш", "اتصال", "Ara", "Telepon", "Panggil")
    }
    var locatorWrite: String {
        text("Написать", "Message", "Yozish", "Ёзиш", "مراسلة", "Mesaj yaz", "Kirim pesan", "Hantar mesej")
    }
    var locatorAsk: String {
        text("Всё хорошо?", "Are you OK?", "Hammasi joyidami?", "Ҳаммаси жойидами?", "هل أنت بخير؟",
             "İyi misin?", "Baik-baik saja?", "Anda okey?")
    }
    var locatorRequest: String {
        text("Запросить геопозицию", "Request location", "Joylashuvni so‘rash", "Жойлашувни сўраш", "طلب الموقع",
             "Konum iste", "Minta lokasi", "Minta lokasi")
    }
    var locatorSent: String {
        text("Запрос отправлен", "Request sent", "So‘rov yuborildi", "Сўров юборилди", "تم إرسال الطلب", "İstek gönderildi", "Permintaan terkirim", "Permintaan dihantar")
    }
    func locatorRepeatAfter(_ until: Date) -> String {
        let title = text("Повторить после", "Try again after", "Qayta so‘rash vaqti", "Қайта сўраш вақти",
                         "حاول مجددًا بعد", "Tekrar istek zamanı", "Coba lagi setelah", "Cuba lagi selepas")
        return title + " " + until.formatted(.dateTime.hour().minute().locale(locatorLocale))
    }
    var locatorWarning: String {
        text("Экстренные службы не вызваны. Свяжитесь с близким напрямую.",
             "Emergency services have not been called. Contact your loved one directly.",
             "Favqulodda xizmatlar chaqirilmadi. Yaqiningiz bilan bog‘laning.",
             "Фавқулодда хизматлар чақирилмади. Яқинингиз билан боғланинг.",
             "لم يتم الاتصال بالطوارئ. تواصل مع قريبك مباشرةً.",
             "Acil servis aranmadı. Yakınınızla doğrudan iletişime geçin.",
             "Layanan darurat belum dihubungi. Hubungi orang terdekat Anda secara langsung.",
             "Perkhidmatan kecemasan belum dihubungi. Hubungi orang tersayang secara langsung.")
    }
    var locatorPlanNote: String {
        text("На карте указаны места из плана поездки. Здесь нет отметок телефона.",
             "The map shows planned stops. It does not show the phone’s position.",
             "Xaritada faqat rejalashtirilgan joylar bor. Telefon joylashuvi ko‘rsatilmaydi.",
             "Харитада фақат режалаштирилган жойлар бор. Телефон жойлашуви кўрсатилмайди.",
             "تظهر على الخريطة محطات الرحلة المخطط لها فقط، ولا يظهر موقع الهاتف.",
             "Haritada yalnızca planlanan duraklar var. Telefonun konumu gösterilmez.",
             "Peta hanya menampilkan tempat yang direncanakan. Lokasi ponsel tidak ditampilkan.",
             "Peta hanya memaparkan tempat yang dirancang. Lokasi telefon tidak dipaparkan.")
    }
    var locatorHistoryClosed: String {
        text("История закрыта", "History is private", "Tarix yopiq", "Тарих ёпиқ",
             "السجل خاص", "Geçmiş gizli", "Riwayat bersifat pribadi", "Sejarah peribadi")
    }
    var locatorHistoryNote: String {
        text("Показаны отдельные замеры за выбранное время. Между точками маршрут неизвестен.",
             "Dots show individual readings in the selected period. The path between them is unknown.",
             "Nuqtalar tanlangan vaqtdagi o‘lchovlarni ko‘rsatadi. Ular orasidagi yo‘l noma’lum.",
             "Нуқталар танланган вақтдаги ўлчовларни кўрсатади. Улар орасидаги йўл номаълум.",
             "تعرض النقاط قياسات منفصلة خلال الفترة المحددة. المسار بينها غير معروف.",
             "Noktalar seçilen süredeki ölçümleri gösterir. Aralarındaki yol bilinmiyor.",
             "Titik menunjukkan pengukuran dalam rentang waktu yang dipilih. Rute antar titik tidak diketahui.",
             "Titik menandakan bacaan dalam tempoh yang dipilih. Laluan antaranya tidak diketahui.")
    }
    var locatorNoReadings: String {
        text("За это время нет точек", "No readings in this period", "Bu davrda nuqtalar yo‘q", "Бу даврда нуқталар йўқ",
             "لا توجد نقاط في هذه الفترة", "Bu aralıkta ölçüm yok", "Tidak ada titik dalam periode ini", "Tiada titik dalam tempoh ini")
    }
    var locatorNoStops: String {
        text("Нет мест для показа", "No stops to display", "Ko‘rsatish uchun joylar yo‘q", "Кўрсатиш учун жойлар йўқ",
             "لا توجد محطات لعرضها", "Gösterilecek durak yok", "Tidak ada tempat untuk ditampilkan", "Tiada tempat untuk dipaparkan")
    }
    var locatorShowRadius: String {
        text("Радиус точности на карте", "Accuracy circle on map", "Xaritada aniqlik doirasi", "Харитада аниқлик доираси",
             "دائرة الدقة على الخريطة", "Haritada doğruluk çemberi", "Lingkaran akurasi di peta", "Bulatan ketepatan pada peta")
    }
    var locatorShowNames: String {
        text("Имена на карте", "Names on map", "Xaritada ismlar", "Харитада исмлар", "الأسماء على الخريطة",
             "Haritada isimler", "Nama di peta", "Nama pada peta")
    }
    var locatorExpand: String {
        text("Показать детали", "Show details", "Tafsilotlarni ko‘rish", "Тафсилотларни кўриш", "عرض التفاصيل",
             "Ayrıntıları göster", "Lihat detail", "Lihat butiran")
    }
    var locatorHide: String {
        text("Свернуть", "Collapse", "Yig‘ish", "Йиғиш", "طيّ", "Daralt", "Ciutkan", "Runtuhkan")
    }

    func locatorStop(_ place: FamilyLocatorPlace) -> String {
        if place.kind == "airport" { return place.code }
        let city = L10n.text(place.code == "makkah" ? "city_makkah" : "city_madinah", language)
        if place.kind == "hotel" { return (place.name ?? FamilyRight.hotels.title(language)) + " · " + city }
        return city
    }

    private var locatorLocale: Locale { Locale(identifier: language.localeIdentifier) }

    func locatorTime(_ stamp: Double) -> String {
        Date(timeIntervalSince1970: stamp / 1000).formatted(
            .dateTime.day().month(.abbreviated).hour().minute().locale(locatorLocale))
    }

    func locatorAge(_ row: FamilyLocatorMapRow, now: Date) -> String {
        let status = locatorStatus(row.status)
        guard let point = row.point else { return status }
        let when = Date(timeIntervalSince1970: point.measuredAt / 1000)
        let relative = RelativeDateTimeFormatter()
        relative.locale = locatorLocale
        relative.unitsStyle = .short
        relative.dateTimeStyle = .named
        return status + " · " + relative.localizedString(for: min(when, now), relativeTo: now)
    }

    func locatorAccuracy(_ point: FamilySharedPoint) -> String {
        "± " + Measurement(value: point.accuracyMeters.rounded(.up), unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locatorLocale))
    }

    func locatorPeriod(_ hours: Int) -> String {
        Measurement(value: Double(hours), unit: UnitDuration.hours)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locatorLocale))
    }
}
