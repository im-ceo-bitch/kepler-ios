import Foundation

/// Presentation for a travelling party. Its roster never includes observers.
struct TogetherHomeCopy {
    let language: AppSettingsStore.Language
    var observer: FamilyObserverCopy { .init(language: language) }
    var location: FamilyLocationCopy { .init(language: language) }
    var sender: FamilySenderCopy { .init(language: language) }
    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String,
                   _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }
    var party: String {
        t("Вместе в поездке", "Travelling together", "Birga safarda", "Бирга сафарда",
          "نسافر معًا", "Birlikte seyahat", "Bepergian bersama", "Mengembara bersama")
    }
    var observers: String {
        t("Наблюдатели", "Observers", "Kuzatuvchilar", "Кузатувчилар",
          "المتابعون", "Takipçiler", "Pengamat", "Pemerhati")
    }
    var add: String {
        t("Добавить близкого", "Add a loved one", "Yaqinimni qo‘shish", "Яқинимни қўшиш",
          "إضافة شخص مقرّب", "Yakınını ekle", "Tambahkan orang terdekat", "Tambah orang tersayang")
    }
    var inviteHint: String {
        t("Покажите близкому свой QR-код. Он сможет присоединиться и с другой бронью.",
          "Show your QR code to a loved one. They can join even with a separate booking.",
          "Yaqiningizga QR-kodingizni ko‘rsating. U boshqa bron bilan ham qo‘shila oladi.",
          "Яқинингизга QR-кодингизни кўрсатинг. У бошқа брон билан ҳам қўшила олади.",
          "اعرض رمز QR على قريبك. يمكنه الانضمام حتى إذا كان حجزه منفصلًا.",
          "QR kodunu yakınına göster. Ayrı rezervasyonu olsa da katılabilir.",
          "Tunjukkan kode QR Anda. Orang terdekat dapat bergabung meski memesan secara terpisah.",
          "Tunjukkan kod QR anda. Orang tersayang boleh menyertai walaupun tempahan berasingan.")
    }
    var myTrip: String {
        t("Моя поездка", "My trip", "Safarim", "Сафарим", "رحلتي", "Seyahatim", "Perjalanan saya", "Perjalanan saya")
    }
    var people: String {
        t("Участники", "Travellers", "Ishtirokchilar", "Иштирокчилар", "المشاركون", "Yolcular", "Peserta", "Peserta")
    }
    var mine: String {
        t("Вы", "You", "Siz", "Сиз", "أنت", "Siz", "Anda", "Anda")
    }
    var nearby: String {
        t("Найти поблизости", "Find nearby", "Yaqindan qidirish", "Яқиндан қидириш",
          "البحث بالقرب منك", "Yakında bul", "Cari di sekitar", "Cari berdekatan")
    }
    var mapsUnavailable: String {
        t("Не удалось открыть Apple Карты.", "Couldn’t open Apple Maps.", "Apple Maps ochilmadi.", "Apple Maps очилмади.",
          "تعذّر فتح خرائط Apple.", "Apple Haritalar açılamadı.", "Apple Maps tidak dapat dibuka.", "Apple Maps tidak dapat dibuka.")
    }
    var directions: String {
        t("Пешком в Apple Картах", "Walk with Apple Maps", "Apple Maps’da piyoda yo‘l", "Apple Maps’да пиёда йўл",
          "اتجاهات المشي في خرائط Apple", "Apple Haritalar’da yürüme tarifi",
          "Rute jalan kaki di Apple Maps", "Laluan berjalan kaki di Apple Maps")
    }
    var meeting: String {
        t("Место встречи", "Meeting point", "Uchrashuv joyi", "Учрашув жойи",
          "نقطة اللقاء", "Buluşma noktası", "Titik temu", "Tempat pertemuan")
    }
    var setMeeting: String {
        t("Назначить место встречи", "Set meeting point", "Uchrashuv joyini belgilash", "Учрашув жойини белгилаш",
          "تحديد نقطة اللقاء", "Buluşma yeri belirle", "Tentukan titik temu", "Tetapkan tempat pertemuan")
    }
    var editMeeting: String {
        t("Изменить место встречи", "Change meeting point", "Uchrashuv joyini o‘zgartirish", "Учрашув жойини ўзгартириш",
          "تغيير نقطة اللقاء", "Buluşma yerini değiştir", "Ubah titik temu", "Tukar tempat pertemuan")
    }
    var meetingLabel: String {
        t("Ориентир, этаж, время", "Landmark, floor, time", "Mo‘ljal, qavat, vaqt", "Мўлжал, қават, вақт",
          "معلم، طابق، وقت", "İşaret, kat, saat", "Patokan, lantai, waktu", "Mercu tanda, tingkat, masa")
    }
    var choosePoint: String {
        t("Нажмите на карту или выберите своё местоположение. Сохранённую точку увидят все участники.",
          "Tap the map or use your location. All travellers will see the saved point.",
          "Xaritani bosing yoki o‘z joyingizni tanlang. Saqlangan nuqta hammaga ko‘rinadi.",
          "Харитани босинг ёки ўз жойингизни танланг. Сақланган нуқта ҳаммага кўринади.",
          "اضغط على الخريطة أو اختر موقعك. ستظهر النقطة المحفوظة لجميع المشاركين.",
          "Haritaya dokun veya kendi konumunu seç. Herkes kaydedilen noktayı görebilir.",
          "Ketuk peta atau gunakan lokasi Anda. Semua peserta akan melihat titik tersimpan.",
          "Ketik peta atau gunakan lokasi anda. Semua peserta akan melihat tempat yang disimpan.")
    }
    var usePosition: String {
        t("Выбрать моё местоположение", "Use my location", "Joylashuvimni tanlash", "Жойлашувимни танлаш",
          "استخدام موقعي", "Konumumu kullan", "Gunakan lokasi saya", "Gunakan lokasi saya")
    }
    var myPosition: String {
        t("Моё местоположение", "My location", "Joylashuvim", "Жойлашувим",
          "موقعي", "Konumum", "Lokasi saya", "Lokasi saya")
    }
    var going: String {
        t("Иду к месту встречи", "On my way to the meeting point", "Uchrashuv joyiga ketyapman", "Учрашув жойига кетяпман",
          "في طريقي إلى نقطة اللقاء", "Buluşma yerine gidiyorum", "Menuju titik temu", "Dalam perjalanan ke tempat pertemuan")
    }
    var signalAudience: String {
        t("Все участники увидят сообщение при обновлении. Экстренные службы вызваны не будут.",
          "Everyone in this trip will see your update on refresh. This does not call emergency services.",
          "Xabar yangilanganda barcha ishtirokchilarga ko‘rinadi. Favqulodda xizmatlar chaqirilmaydi.",
          "Хабар янгиланганда барча иштирокчиларга кўринади. Фавқулодда хизматлар чақирилмайди.",
          "سيرى المشاركون رسالتك عند التحديث. لن يتم الاتصال بالطوارئ.",
          "Yenilendiğinde mesajını herkes görür. Acil servis aranmaz.",
          "Semua peserta akan melihat pesan saat memuat ulang. Layanan darurat tidak dihubungi.",
          "Semua peserta akan melihat mesej selepas muat semula. Perkhidmatan kecemasan tidak dihubungi.")
    }
    var audience: String {
        t("Кто увидит мою геопозицию", "Who can see my location", "Joylashuvimni kim ko‘radi", "Жойлашувимни ким кўради",
          "من يمكنه رؤية موقعي", "Konumumu kimler görebilir", "Siapa yang dapat melihat lokasi saya", "Siapa boleh melihat lokasi saya")
    }
    var sound: String {
        t("Разрешить запрос звука", "Allow sound requests", "Ovoz so‘roviga ruxsat", "Овоз сўровига рухсат",
          "السماح بطلب تشغيل صوت", "Ses isteklerine izin ver", "Izinkan permintaan bunyi", "Benarkan permintaan bunyi")
    }
    var soundHint: String {
        t("Звук включится только с Вашего согласия.", "The sound plays only when you agree.",
          "Ovoz faqat roziligingiz bilan yoqiladi.", "Овоз фақат розилигингиз билан ёқилади.",
          "لن يُشغَّل الصوت إلا بموافقتك.", "Ses yalnızca onayınla çalınır.",
          "Bunyi hanya diputar jika Anda setuju.", "Bunyi hanya dimainkan dengan persetujuan anda.")
    }
    var remove: String {
        t("Исключить участника", "Remove traveller", "Ishtirokchini chiqarish", "Иштирокчини чиқариш",
          "إزالة المشارك", "Katılımcıyı çıkar", "Keluarkan peserta", "Keluarkan peserta")
    }
    var leave: String {
        t("Выйти из группы", "Leave group", "Guruhdan chiqish", "Гуруҳдан чиқиш",
          "مغادرة المجموعة", "Gruptan ayrıl", "Keluar dari grup", "Keluar daripada kumpulan")
    }
    var dissolve: String {
        t("Завершить для всех", "End for everyone", "Hamma uchun yakunlash", "Ҳамма учун якунлаш",
          "الإنهاء للجميع", "Herkes için sonlandır", "Akhiri untuk semua", "Tamatkan untuk semua")
    }
    var leaveHint: String {
        t("Доступ к общей карте и месту встречи закроется. Бронирования сохранятся.",
          "Access to the shared map and meeting point will end. Bookings are unaffected.",
          "Umumiy xarita va uchrashuv joyi yopiladi. Bronlar saqlanadi.",
          "Умумий харита ва учрашув жойи ёпилади. Бронлар сақланади.",
          "سينتهي الوصول إلى الخريطة ونقطة اللقاء. ستظل الحجوزات كما هي.",
          "Ortak harita ve buluşma yerine erişim kapanır. Rezervasyonlar değişmez.",
          "Akses ke peta bersama dan titik temu akan berakhir. Pemesanan tidak terpengaruh.",
          "Akses ke peta bersama dan tempat pertemuan akan tamat. Tempahan kekal.")
    }
    func signal(_ kind: String?) -> String? {
        switch kind {
        case "arrived": return observer.arrivedMessage
        case "ok": return observer.okMessage
        case "help": return observer.helpMessage
        case "going": return going
        default: return nil
        }
    }
    func participant(_ member: TogetherMember) -> String {
        member.name.isEmpty ? IumrahTripPanel.lovedOnes.title(language) : member.name
    }
    func title(for room: TogetherRoom) -> String {
        guard room.me != room.owner else { return myTrip }
        if let host = room.members.first(where: { $0.id == room.owner }), !host.name.isEmpty {
            return host.name + " · " + location.until(Date(timeIntervalSince1970: room.until / 1_000))
        }
        return location.until(Date(timeIntervalSince1970: room.until / 1_000))
    }
    func age(_ member: TogetherMember, now: Date) -> String {
        guard let point = member.visiblePoint(now) else { return observer.locatorStatus(.unavailable) }
        let stamp = Date(timeIntervalSince1970: point.measuredAt / 1_000)
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.unitsStyle = .short
        let status = observer.locatorStatus(now.timeIntervalSince(stamp) >= 300 ? .stale : .recent)
        return status + " · " + formatter.localizedString(for: min(stamp, now), relativeTo: now)
    }
}

extension TogetherMember {
    func visiblePoint(_ now: Date) -> FamilySharedPoint? {
        guard let point, point.usable(at: now),
              let until, until > now.timeIntervalSince1970 * 1_000 else { return nil }
        return point
    }
}
