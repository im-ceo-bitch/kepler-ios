#if IUMRAH_AI_PILOT
import Foundation

struct IumrahAITravelCopy {
    let language: AppSettingsStore.Language

    private func text(_ en: String, _ ru: String, _ uz: String, _ cy: String,
                      _ tr: String, _ ar: String, _ id: String, _ ms: String) -> String {
        switch language {
        case .english: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        case .turkish: return tr
        case .arabic: return ar
        case .indonesian: return id
        case .malay: return ms
        }
    }

    var title: String {
        text("Flight and pickup tips", "Подсказки по рейсу и встрече", "Reys va kutib olish bo‘yicha maslahatlar",
             "Рейс ва кутиб олиш бўйича маслаҳатлар", "Uçuş ve karşılama önerileri", "تنبيهات الرحلة والاستقبال",
             "Saran penerbangan dan penjemputan", "Cadangan penerbangan dan jemputan")
    }
    var explanation: String {
        text("Compare this trip’s flight and itinerary while the app is open. No messages are sent.",
             "Пока приложение открыто, сверять рейс с программой этой поездки. Без отправки сообщений.",
             "Ilova ochiqligida reys shu safar dasturi bilan solishtiriladi. Xabarlar yuborilmaydi.",
             "Илова очиқлигида рейс шу сафар дастури билан солиштирилади. Хабарлар юборилмайди.",
             "Uygulama açıkken uçuş bu seyahatin programıyla karşılaştırılır. Mesaj gönderilmez.",
             "نقارن موعد الرحلة ببرنامج سفرك هذا أثناء فتح التطبيق. لن نرسل أي رسائل.",
             "Bandingkan penerbangan dengan jadwal perjalanan ini saat aplikasi terbuka. Pesan tidak dikirim.",
             "Bandingkan penerbangan dengan jadual perjalanan ini semasa aplikasi dibuka. Tiada mesej dihantar.")
    }
    var pilot: String {
        text("Test environment · You can edit this draft. Sending is disabled.",
             "Тестовый стенд · Черновик можно изменить. Отправка отключена.",
             "Sinov rejimi · Qoralamani tahrirlashingiz mumkin. Yuborish o‘chirilgan.",
             "Синов режими · Қораламани таҳрирлашингиз мумкин. Юбориш ўчирилган.",
             "Test ortamı · Taslağı düzenleyebilirsiniz. Gönderim kapalı.",
             "بيئة تجريبية · يمكنك تعديل المسودة. الإرسال معطّل.",
             "Mode uji · Draf bisa diedit. Pengiriman dinonaktifkan.",
             "Mod ujian · Draf boleh disunting. Penghantaran dimatikan.")
    }
    var testTrip: String { text("Test trip", "Тестовая поездка", "Sinov safari", "Синов сафари", "Test seyahati", "رحلة تجريبية", "Perjalanan uji", "Perjalanan ujian") }
    var connect: String { text("Open test trip", "Открыть тестовую поездку", "Sinov safarini ochish", "Синов сафарини очиш", "Test seyahatini aç", "فتح الرحلة التجريبية", "Buka perjalanan uji", "Buka perjalanan ujian") }
    var disconnect: String { text("Disconnect trip", "Отключить поездку", "Safarni uzish", "Сафарни узиш", "Bağlantıyı kes", "فصل الرحلة", "Putuskan perjalanan", "Putuskan perjalanan") }
    var expires: String { text("Access until", "Доступ до", "Ruxsat muddati", "Рухсат муддати", "Erişim bitişi", "ينتهي الوصول في", "Akses hingga", "Akses sehingga") }
    var testOnly: String {
        text("Use test credentials only. The key stays in memory until you disconnect or access expires.",
             "Только для данных стенда. Ключ остаётся в памяти до отключения или истечения доступа.",
             "Faqat sinov ma’lumotlari. Kalit ulanish uzilguncha yoki ruxsat muddati tugaguncha xotirada qoladi.",
             "Фақат синов маълумотлари. Калит уланиш узилгунча ёки рухсат муддати тугагунча хотирада қолади.",
             "Yalnızca test bilgileri. Anahtar, bağlantı kesilene veya erişim sona erene kadar bellekte kalır.",
             "لبيانات الاختبار فقط. يبقى المفتاح في الذاكرة حتى قطع الاتصال أو انتهاء الصلاحية.",
             "Hanya untuk data uji. Kunci disimpan di memori hingga akses diputus atau berakhir.",
             "Untuk data ujian sahaja. Kunci kekal dalam memori sehingga akses diputuskan atau tamat.")
    }
    var importFailed: String {
        text("Couldn’t verify access. Check the trip ID, test key and connection.",
             "Не удалось проверить доступ. Проверьте номер поездки, тестовый ключ и подключение.",
             "Ruxsatni tekshirib bo‘lmadi. Safar raqami, sinov kaliti va ulanishni tekshiring.",
             "Рухсатни текшириб бўлмади. Сафар рақами, синов калити ва уланишни текширинг.",
             "Erişim doğrulanamadı. Seyahat numarasını, test anahtarını ve bağlantıyı kontrol edin.",
             "تعذّر التحقّق من الوصول. راجع رقم الرحلة ومفتاح الاختبار والاتصال.",
             "Akses gagal diverifikasi. Periksa ID perjalanan, kunci uji, dan koneksi.",
             "Akses tidak dapat disahkan. Semak ID perjalanan, kunci ujian dan sambungan.")
    }
    func headline(_ reason: IumrahAITransferPolicy.Reason) -> String {
        guard reason.confirmed else {
            return text("Arrival is now expected later", "Прилёт ожидается позже", "Reys kechroq yetib kelishi kutilmoqda",
                        "Рейс кечроқ етиб келиши кутилмоқда", "Uçağın daha geç varması bekleniyor", "يُتوقّع وصول الطائرة في وقت متأخر عن الموعد",
                        "Pesawat diperkirakan tiba lebih lambat", "Pesawat dijangka tiba lebih lewat")
        }
        let n = reason.minutes.formatted(.number.locale(Locale(identifier: language.localeIdentifier)))
        return text("Pickup is \(n) min before the expected arrival", "Встреча на \(n) мин раньше ожидаемого прилёта",
                    "Kutib olish kutilayotgan qo‘nishdan \(n) daqiqa oldin", "Кутиб олиш кутилаётган қўнишдан \(n) дақиқа олдин",
                    "Karşılama beklenen varıştan \(n) dk önce", "موعد الاستقبال يسبق الوصول المتوقع بـ \(n) دقيقة",
                    "Penjemputan \(n) menit sebelum perkiraan tiba", "Jemputan \(n) minit sebelum jangkaan ketibaan")
    }
    var unconfirmed: String {
        text("Pickup time isn’t confirmed. You can check with Care.", "Время встречи не подтверждено. Уточните его у команды Care.",
             "Kutib olish vaqti tasdiqlanmagan. Care jamoasidan so‘rashingiz mumkin.",
             "Кутиб олиш вақти тасдиқланмаган. Care жамоасидан сўрашингиз мумкин.",
             "Karşılama saati onaylanmadı. Care ekibine sorabilirsiniz.", "لم يُؤكّد موعد الاستقبال. يمكنك سؤال فريق Care.",
             "Waktu penjemputan belum dikonfirmasi. Tanyakan kepada tim Care.", "Waktu jemputan belum disahkan. Tanya pasukan Care.")
    }
    var scheduled: String { text("Scheduled arrival", "По расписанию", "Rejadagi qo‘nish", "Режадаги қўниш", "Planlanan varış", "الوصول المجدول", "Jadwal tiba", "Jadual ketibaan") }
    var estimated: String { text("Expected arrival", "Ожидаемый прилёт", "Kutilayotgan qo‘nish", "Кутилаётган қўниш", "Beklenen varış", "الوصول المتوقع", "Perkiraan tiba", "Jangkaan ketibaan") }
    var pickup: String { text("Pickup", "Встреча", "Kutib olish", "Кутиб олиш", "Karşılama", "الاستقبال", "Penjemputan", "Jemputan") }
    var localTime: String { text("Saudi time", "Время Саудовской Аравии", "Saudiya vaqti", "Саудия вақти", "Suudi Arabistan saati", "بتوقيت السعودية", "Waktu Arab Saudi", "Waktu Arab Saudi") }
    var sources: String { text("Sources", "Источники", "Manbalar", "Манбалар", "Kaynaklar", "المصادر", "Sumber", "Sumber") }
    var provider: String { text("Flight updated", "Данные о рейсе обновлены", "Reys yangilandi", "Рейс янгиланди", "Uçuş güncellendi", "آخر تحديث للرحلة", "Pembaruan penerbangan", "Kemas kini penerbangan") }
    var flight: String { text("Flight checked", "Рейс проверен", "Reys tekshirildi", "Рейс текширилди", "Uçuş kontrol edildi", "التحقق من الرحلة", "Penerbangan diperiksa", "Penerbangan disemak") }
    var itinerary: String { text("Itinerary checked", "Программа проверена", "Dastur tekshirildi", "Дастур текширилди", "Program kontrol edildi", "التحقق من البرنامج", "Jadwal diperiksa", "Jadual disemak") }
    var prepare: String { text("Draft a message to Care", "Подготовить сообщение в Care", "Care uchun xabar tayyorlash", "Care учун хабар тайёрлаш", "Care için mesaj hazırla", "إعداد رسالة لفريق Care", "Buat draf pesan ke Care", "Sediakan draf mesej kepada Care") }
    var later: String { text("In 30 min", "Через 30 мин", "30 daqiqadan so‘ng", "30 дақиқадан сўнг", "30 dk sonra", "بعد ٣٠ دقيقة", "Dalam 30 menit", "Dalam 30 minit") }
    var hide: String { text("Hide", "Скрыть", "Yashirish", "Яшириш", "Gizle", "إخفاء", "Sembunyikan", "Sembunyikan") }
    var withdrawn: String {
        text("The trip details changed or could not be verified. Review the itinerary before writing to Care.",
             "Данные поездки изменились или их не удалось проверить. Сверьтесь с программой перед обращением в Care.",
             "Safar ma’lumoti o‘zgardi yoki tekshirib bo‘lmadi. Care’ga yozishdan oldin dasturni tekshiring.",
             "Сафар маълумоти ўзгарди ёки текшириб бўлмади. Care’га ёзишдан олдин дастурни текширинг.",
             "Seyahat bilgileri değişti veya doğrulanamadı. Care’e yazmadan önce programı kontrol edin.",
             "تغيّرت بيانات الرحلة أو تعذّر التحقّق منها. راجع البرنامج قبل مراسلة فريق Care.",
             "Detail perjalanan berubah atau tidak dapat diverifikasi. Periksa jadwal sebelum menghubungi Care.",
             "Butiran perjalanan berubah atau tidak dapat disahkan. Semak jadual sebelum menghubungi Care.")
    }

    // Avoid device calendars and time zones silently changing dates around midnight.
    func date(_ instant: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = IumrahTravelContextPolicy.zone
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        let day = formatter.string(from: instant)
        formatter.dateFormat = "HH:mm"
        return day + " · " + isolated(formatter.string(from: instant))
    }
    func isolated(_ value: String) -> String {
        language.isRightToLeft ? "\u{2066}" + value + "\u{2069}" : value
    }
    func draft(_ reason: IumrahAITransferPolicy.Reason) -> String {
        let route = isolated(reason.flightNumber + " → " + reason.airport)
        let question = text("Could you check the pickup time?", "Подскажите, пожалуйста, во сколько меня встретят?",
                            "Iltimos, kutib olish vaqtini aniqlab bera olasizmi?", "Илтимос, кутиб олиш вақтини аниқлаб бера оласизми?",
                            "Karşılama saatini kontrol edebilir misiniz?", "هل يمكنكم التأكد من موعد الاستقبال؟",
                            "Bisakah Anda memeriksa waktu penjemputan?", "Boleh semak waktu jemputan?")
        var lines = [route, estimated + " · " + date(reason.estimated) + " (" + localTime + ")"]
        if reason.confirmed { lines.append(pickup + " · " + date(reason.pickup)) }
        lines.append(question)
        return lines.joined(separator: "\n")
    }
}
#endif
