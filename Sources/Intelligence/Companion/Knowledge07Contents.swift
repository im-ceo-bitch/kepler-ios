#if IUMRAH_AI_PILOT
import Foundation

enum Knowledge07Site: String, Hashable, Identifiable, Sendable {
    case rites, permit, visa
    var id: String { rawValue }

    /// Fixed first-party destinations, checked 2027-01-02. No identity, booking,
    /// search terms, query parameters, device locale or session token appended.
    func destination(arabic: Bool) -> URL? {
        switch self {
        case .rites: return URL(string: "https://umrah.nusuk.sa/Journey")
        case .permit:
            return URL(string: arabic ? "https://www.nusuk.sa/service/umrah-permit/" :
                                        "https://www.nusuk.sa/en/service/umrah-permit/")
        case .visa: return URL(string: "https://visa.visitsaudi.com/")
        }
    }
}

struct Knowledge07Article: Identifiable, Sendable {
    var id: String { topic.rawValue }
    let topic: Knowledge07Topic
    let title: String
    let first: String
    let next: String
    let origin: String?
    let sites: [Knowledge07Site]

    init(_ topic: Knowledge07Topic, _ title: String, _ first: String, _ next: String,
         origin: String? = nil, sites: [Knowledge07Site] = []) {
        self.topic = topic
        self.title = title
        self.first = first
        self.next = next
        self.origin = origin
        self.sites = sites
    }

    /// Fold accents and Uzbek apostrophe variants only in the search index.
    /// Keep the reading text, official links and search field untouched.
    private static func normalize(_ text: String, locale: Locale) -> String {
        let plain = text.lowercased(with: locale).folding(options: [.widthInsensitive], locale: locale)
        let skip = CharacterSet.nonBaseCharacters.union(CharacterSet(charactersIn: "'‘’ʻʼ`ـ"))
        return String(String.UnicodeScalarView(plain.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !skip.contains($0)
        }))
    }

    func matches(_ query: String, locale: Locale) -> Bool {
        let words = Self.normalize(String(query.prefix(128)), locale: locale).split(whereSeparator: { $0.isWhitespace })
        if words.isEmpty { return true }
        if !sites.isEmpty, Knowledge07Topic.reference(in: query) == topic { return true }
        let hosts = sites.compactMap { $0.destination(arabic: false)?.host }
        let fields = [title, first, next, origin ?? ""] + hosts
        let index = Self.normalize(fields.joined(separator: " "), locale: locale)
        return words.allSatisfy { index.contains(String($0)) }
    }
}

struct Knowledge07Copy {
    let language: AppSettingsStore.Language
    static let version = "1.0"
    static let publication = "2027-01-02"

    var editionDate: String {
        var calendar = Calendar(identifier: .gregorian)
        guard let utc = TimeZone(secondsFromGMT: 0) else { return Self.publication }
        calendar.timeZone = utc
        let fields = Self.publication.split(separator: "-").compactMap { Int($0) }
        guard fields.count == 3,
              let date = calendar.date(from: DateComponents(year: fields[0], month: fields[1], day: fields[2]))
        else { return Self.publication }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.calendar = calendar
        formatter.timeZone = utc
        formatter.setLocalizedDateFormatFromTemplate("dMMMMyyyy")
        return formatter.string(from: date)
    }

    // Sources in this client revision. Internal articles describe how to use the app.
    // No synchronized status, religious ruling or personal eligibility is inferred.
    func article(_ topic: Knowledge07Topic) -> Knowledge07Article {
        switch topic {
        // Core/IumrahJourneyState.swift, Intelligence/Travel/AITripSurface05.swift
        case .prepare: return .init(topic, prepare, prepareFirst, prepareNext, origin: tripSource)
        // Views/Wallet/IumrahTravelWalletView.swift
        case .documents: return .init(topic, documents, documentsFirst, documentsNext, origin: walletSource)
        // Views/Package/FinalPackageView.swift
        case .terms: return .init(topic, terms, termsFirst, termsNext, origin: packageSource)
        // Models/BookingModels.swift • BookingItineraryItem
        case .itinerary: return .init(topic, itinerary, itineraryFirst, itineraryNext, origin: itinerarySource)
        // Intelligence/Travel/IumrahAITransferPolicy.swift
        case .transfer: return .init(topic, transfer, transferFirst, transferNext, origin: transferSource)
        // Views/Chat/BookingChatView.swift, Intelligence/Travel/AITripSurface05.swift
        case .support: return .init(topic, support, supportFirst, supportNext, origin: careSource)
        case .rituals: return .init(topic, rituals, ritualsFirst, ritualsNext, sites: [.rites, .permit])
        case .visa: return .init(topic, visa, visaFirst, visaNext, sites: [.visa])
        }
    }

    func label(_ site: Knowledge07Site) -> String {
        switch site {
        case .rites: return journeyLink
        case .permit: return permitLink
        case .visa: return "Saudi eVisa"
        }
    }

    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String, _ ar: String,
                   _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var title: String {
        t("Памятка паломника",
          "Pilgrim guide",
          "Ziyoratchi uchun qo‘llanma",
          "Зиёратчи учун қўлланма",
          "دليل المعتمر",
          "Umre rehberi",
          "Panduan jemaah",
          "Panduan jemaah")
    }
    var search: String {
        t("Поиск по памятке",
          "Search the guide",
          "Qo‘llanmadan qidirish",
          "Қўлланмадан қидириш",
          "البحث في الدليل",
          "Rehberde ara",
          "Cari di panduan",
          "Cari dalam panduan")
    }
    var empty: String {
        t("Попробуйте другое слово",
          "Try another word",
          "Boshqa so‘z bilan izlang",
          "Бошқа сўз билан изланг",
          "جرّب كلمة أخرى",
          "Başka bir kelime deneyin",
          "Coba kata lain",
          "Cuba perkataan lain")
    }
    var before: String {
        t("До вылета",
          "Before departure",
          "Parvozdan oldin",
          "Парвоздан олдин",
          "قبل السفر",
          "Uçuştan önce",
          "Sebelum berangkat",
          "Sebelum berlepas")
    }
    var during: String {
        t("В пути",
          "On the way",
          "Safarda",
          "Сафарда",
          "أثناء الرحلة",
          "Yolculukta",
          "Dalam perjalanan",
          "Dalam perjalanan")
    }
    var official: String {
        t("Официальные источники",
          "Official sources",
          "Rasmiy manbalar",
          "Расмий манбалар",
          "مصادر رسمية",
          "Resmî kaynaklar",
          "Sumber resmi",
          "Sumber rasmi")
    }
    var offline: String {
        t("Можно читать без интернета",
          "Available offline",
          "Internetsiz ham o‘qish mumkin",
          "Интернетсиз ҳам ўқиш мумкин",
          "يمكن قراءة الدليل دون اتصال",
          "Çevrimdışı okunabilir",
          "Bisa dibaca tanpa internet",
          "Boleh dibaca tanpa internet")
    }
    var web: String {
        t("Для перехода на сайт нужен интернет.",
          "You need a connection to visit the website.",
          "Saytni ochish uchun internet kerak.",
          "Сайтни очиш учун интернет керак.",
          "تحتاج إلى اتصال بالإنترنت لفتح الموقع.",
          "Siteyi açmak için internet bağlantısı gerekir.",
          "Perlu internet untuk membuka situs.",
          "Sambungan internet diperlukan untuk membuka laman web.")
    }
    var edition: String {
        t("Версия памятки",
          "Guide edition",
          "Qo‘llanma nashri",
          "Қўлланма нашри",
          "إصدار الدليل",
          "Rehber sürümü",
          "Edisi panduan",
          "Edisi panduan")
    }
    var basis: String {
        t("На чём основана подсказка",
          "Guide source",
          "Manba",
          "Манба",
          "مصدر الإرشادات",
          "Rehberin kaynağı",
          "Sumber panduan",
          "Sumber panduan")
    }
    var prepare: String {
        t("Как проверить бронирование",
          "How to check your booking",
          "Bronni qanday tekshirish mumkin",
          "Бронни қандай текшириш мумкин",
          "كيف تتحقق من حجزك",
          "Rezervasyon kontrolü",
          "Cara memeriksa pemesanan",
          "Cara menyemak tempahan")
    }
    var prepareFirst: String {
        t("В «Поездках» выберите нужное бронирование. Сверьте даты, направление и число путешественников.",
          "Open your booking in Trips. Check the dates, destination and number of travellers.",
          "Safarlar bo‘limida bronni oching. Sana, yo‘nalish va yo‘lovchilar sonini tekshiring.",
          "Сафарлар бўлимида бронни очинг. Сана, йўналиш ва йўловчилар сонини текширинг.",
          "افتح الحجز في قسم الرحلات وراجع التواريخ والوجهة وعدد المسافرين.",
          "Seyahatler bölümünde rezervasyonu açın. Tarihleri, varış noktasını ve kişi sayısını kontrol edin.",
          "Buka pemesanan di Perjalanan. Periksa tanggal, tujuan, dan jumlah peserta.",
          "Buka tempahan dalam Perjalanan. Semak tarikh, destinasi dan bilangan penumpang.")
    }
    var prepareNext: String {
        t("Если наличие ещё проверяют, дождитесь ответа по бронированию. Близкая дата вылета сама по себе не подтверждает поездку.",
          "If availability is being checked, wait for an update. A departure date alone does not confirm the booking.",
          "Joy borligi tekshirilayotgan bo‘lsa, javobni kuting. Jo‘nash sanasi yaqinlashgani bron tasdiqlanganini anglatmaydi.",
          "Жой борлиги текширилаётган бўлса, жавобни кутинг. Жўнаш санаси яқинлашгани брон тасдиқланганини англатмайди.",
          "إذا كان التوفر قيد التحقق فانتظر تحديث الحجز. اقتراب موعد المغادرة لا يعني تأكيد الحجز.",
          "Müsaitlik kontrol ediliyorsa güncellemeyi bekleyin. Kalkış tarihinin yaklaşması rezervasyonun onaylandığı anlamına gelmez.",
          "Jika ketersediaan sedang diperiksa, tunggu kabar. Tanggal keberangkatan yang sudah dekat belum berarti pesanan sudah dikonfirmasi.",
          "Jika ketersediaan sedang disemak, tunggu maklum balas. Tarikh berlepas yang semakin hampir tidak bermakna tempahan telah disahkan.")
    }
    var tripSource: String {
        t("Поездки и статусы бронирования",
          "Trips and booking status",
          "Safarlar va bron holati",
          "Сафарлар ва брон ҳолати",
          "الرحلات وحالة الحجز",
          "Seyahatler ve rezervasyon durumu",
          "Perjalanan dan status pemesanan",
          "Perjalanan dan status tempahan")
    }
    var documents: String {
        t("Документы без интернета",
          "Offline documents",
          "Hujjatlarni internetsiz ochish",
          "Ҳужжатларни интернетсиз очиш",
          "المستندات دون اتصال",
          "Çevrimdışı belgeler",
          "Dokumen tanpa internet",
          "Dokumen tanpa internet")
    }
    var documentsFirst: String {
        t("Пока есть интернет, откройте «Документы» и проверьте, чьи билеты и ваучеры уже доступны. Сохраните нужные файлы на устройстве и убедитесь, что они открываются.",
          "While online, open Documents. Check whose tickets and vouchers are available. Save the files you need on this device and make sure you can open them.",
          "Internet borida Hujjatlar bo‘limida kimning chipta va vaucherlari tayyorligini tekshiring. Kerakli fayllarni qurilmaga saqlab, ochib ko‘ring.",
          "Интернет борида Ҳужжатлар бўлимида кимнинг чипта ва ваучерлари тайёрлигини текширинг. Керакли файлларни қурилмага сақлаб, очиб кўринг.",
          "افتح المستندات وأنت متصل وتحقق من التذاكر والقسائم المتاحة لكل مسافر. احفظ الملفات اللازمة على جهازك وتأكد من إمكان فتحها.",
          "İnternet varken Belgeler bölümünde kimlerin bilet ve kuponlarının hazır olduğunu kontrol edin. Gerekli dosyaları cihaza kaydedip açmayı deneyin.",
          "Saat terhubung ke internet, buka Dokumen dan periksa tiket serta voucher tiap peserta. Simpan berkas yang diperlukan di perangkat dan coba buka.",
          "Semasa dalam talian, buka Dokumen dan semak tiket serta baucar setiap penumpang. Simpan fail yang diperlukan pada peranti dan cuba bukanya.")
    }
    var documentsNext: String {
        t("Если рейс или отель изменился, подключитесь к сети и проверьте новую версию документа. Сохранённая копия может устареть.",
          "If your flight or hotel changes, reconnect and check for an updated document. Your saved copy may be out of date.",
          "Reys yoki mehmonxona o‘zgarsa, internetga ulanib, hujjatning yangi nusxasini tekshiring. Saqlangan nusxa eskirgan bo‘lishi mumkin.",
          "Рейс ёки меҳмонхона ўзгарса, интернетга уланиб, ҳужжатнинг янги нусхасини текширинг. Сақланган нусха эскирган бўлиши мумкин.",
          "إذا تغيّرت الرحلة أو الفندق فاتصل بالإنترنت وتحقق من النسخة الأحدث للمستند. قد تكون النسخة المحفوظة قديمة.",
          "Uçuş veya otel değişirse internete bağlanıp güncel belgeyi kontrol edin. Kayıtlı kopya eski olabilir.",
          "Jika penerbangan atau hotel berubah, hubungkan kembali ke internet dan periksa dokumen terbaru. Salinan yang disimpan bisa kedaluwarsa.",
          "Jika penerbangan atau hotel berubah, sambung semula ke internet dan semak dokumen terkini. Salinan yang disimpan mungkin sudah lapuk.")
    }
    var walletSource: String {
        t("Документы поездки",
          "Trip documents",
          "Safar hujjatlari",
          "Сафар ҳужжатлари",
          "مستندات الرحلة",
          "Seyahat belgeleri",
          "Dokumen perjalanan",
          "Dokumen perjalanan")
    }
    var terms: String {
        t("Что входит в стоимость",
          "What the price includes",
          "Narxga nimalar kiradi",
          "Нархга нималар киради",
          "ما الذي يشمله السعر",
          "Fiyata dâhil olanlar",
          "Rincian harga",
          "Perkara yang termasuk dalam harga")
    }
    var termsFirst: String {
        t("В итоговом расчёте проверьте услуги и сумму за всю группу. Если выбираете другой номер, заново сверьте питание и условия отмены.",
          "Review the services and the total for your whole group. If you switch rooms, check the meal plan and cancellation terms again.",
          "Yakuniy hisobda xizmatlar va butun guruh uchun summani tekshiring. Xonani o‘zgartirsangiz, ovqatlanish va bekor qilish shartlarini qayta ko‘ring.",
          "Якуний ҳисобда хизматлар ва бутун гуруҳ учун суммани текширинг. Хонани ўзгартирсангиз, овқатланиш ва бекор қилиш шартларини қайта кўринг.",
          "راجع الخدمات والمبلغ الإجمالي للمجموعة كلها. إذا اخترت غرفة أخرى فراجع الوجبات وشروط الإلغاء من جديد.",
          "Hizmetleri ve tüm grubun toplam tutarını kontrol edin. Odayı değiştirirseniz yemek planına ve iptal koşullarına tekrar bakın.",
          "Periksa layanan dan total biaya untuk seluruh rombongan. Jika berganti kamar, periksa kembali paket makan dan ketentuan pembatalan.",
          "Semak perkhidmatan dan jumlah untuk seluruh kumpulan. Jika menukar bilik, semak semula pelan makanan dan syarat pembatalan.")
    }
    var termsNext: String {
        t("Уточните срок отмены и сумму возврата для каждой услуги в условиях выбранного предложения. Если данных нет, спросите поддержку до подтверждения.",
          "Check the cancellation deadline and refund amount for each service in your offer. If either is missing, ask support before you confirm.",
          "Tanlangan taklifda har bir xizmatning bekor qilish muddati va qaytariladigan summasini tekshiring. Ma’lumot yetishmasa, tasdiqlashdan oldin yordam xizmatiga yozing.",
          "Танланган таклифда ҳар бир хизматнинг бекор қилиш муддати ва қайтариладиган суммасини текширинг. Маълумот етишмаса, тасдиқлашдан олдин ёрдам хизматига ёзинг.",
          "تحقق في العرض المختار من آخر موعد للإلغاء ومبلغ الاسترداد لكل خدمة. إذا غابت التفاصيل فاسأل الدعم قبل التأكيد.",
          "Seçtiğiniz teklifte her hizmetin son iptal tarihini ve iade tutarını kontrol edin. Bilgi eksikse onaylamadan önce desteğe sorun.",
          "Lihat batas pembatalan dan jumlah pengembalian dana untuk tiap layanan dalam penawaran. Jika belum jelas, tanyakan ke dukungan sebelum mengonfirmasi.",
          "Semak tarikh akhir pembatalan dan jumlah bayaran balik setiap perkhidmatan dalam tawaran. Jika butiran tiada, tanya pasukan sokongan sebelum mengesahkan.")
    }
    var packageSource: String {
        t("Итог поездки и условия бронирования",
          "Trip summary and booking terms",
          "Safar yakuni va bron shartlari",
          "Сафар якуни ва брон шартлари",
          "ملخص الرحلة وشروط الحجز",
          "Seyahat özeti ve rezervasyon koşulları",
          "Ringkasan perjalanan dan ketentuan pemesanan",
          "Ringkasan perjalanan dan syarat tempahan")
    }
    var itinerary: String {
        t("Что запланировано на завтра",
          "What’s planned for tomorrow",
          "Ertangi reja",
          "Эртанги режа",
          "ماذا في برنامج الغد",
          "Yarının programı",
          "Jadwal besok",
          "Jadual esok")
    }
    var itineraryFirst: String {
        t("В программе поездки найдите завтрашнюю дату. Для каждого события сверьте местное время, место и примечания.",
          "Find tomorrow’s date in the itinerary. Check the local time, location and notes for each event.",
          "Safar dasturida ertangi sanani toping. Har bir tadbirning mahalliy vaqti, joyi va izohlarini tekshiring.",
          "Сафар дастурида эртанги санани топинг. Ҳар бир тадбирнинг маҳаллий вақти, жойи ва изоҳларини текширинг.",
          "ابحث عن تاريخ الغد في برنامج الرحلة. راجع التوقيت المحلي والمكان والملاحظات لكل موعد.",
          "Seyahat programında yarının tarihini bulun. Her etkinliğin yerel saatini, konumunu ve notlarını kontrol edin.",
          "Cari tanggal besok di jadwal perjalanan. Periksa waktu setempat, lokasi, dan catatan setiap kegiatan.",
          "Cari tarikh esok dalam jadual perjalanan. Semak waktu tempatan, tempat dan nota setiap aktiviti.")
    }
    var itineraryNext: String {
        t("Если время не указано или видна сохранённая копия, обновите программу при подключении к сети. Пустое расписание может означать, что план ещё не опубликован.",
          "If a time is missing or you see a saved copy, refresh the itinerary when online. An empty day may mean the schedule hasn’t been published yet.",
          "Vaqt ko‘rsatilmagan yoki saqlangan nusxa ochilgan bo‘lsa, internetga ulanib dasturni yangilang. Jadval bo‘sh bo‘lsa, reja hali e’lon qilinmagan bo‘lishi mumkin.",
          "Вақт кўрсатилмаган ёки сақланган нусха очилган бўлса, интернетга уланиб дастурни янгиланг. Жадвал бўш бўлса, режа ҳали эълон қилинмаган бўлиши мумкин.",
          "إذا غاب الوقت أو ظهرت نسخة محفوظة فحدّث البرنامج عند الاتصال. قد يكون الجدول فارغًا لأن الخطة لم تُنشر بعد.",
          "Saat eksikse veya kayıtlı bir kopya görüyorsanız internete bağlanınca programı yenileyin. Gün boşsa program henüz yayımlanmamış olabilir.",
          "Jika waktu belum tertera atau yang tampil adalah salinan tersimpan, perbarui jadwal saat terhubung ke internet. Jadwal kosong bisa berarti rencana belum diterbitkan.",
          "Jika masa tidak tertera atau salinan tersimpan dipaparkan, kemas kini jadual apabila dalam talian. Jadual kosong mungkin bermakna rancangan belum diterbitkan.")
    }
    var itinerarySource: String {
        t("Программа поездки",
          "Itinerary",
          "Safar dasturi",
          "Сафар дастури",
          "برنامج الرحلة",
          "Seyahat programı",
          "Jadwal perjalanan",
          "Jadual perjalanan")
    }
    var transfer: String {
        t("Где встретить водителя",
          "Where to meet your driver",
          "Haydovchi bilan uchrashuv joyi",
          "Ҳайдовчи билан учрашув жойи",
          "أين تلتقي بالسائق",
          "Sürücüyle buluşma noktası",
          "Tempat bertemu pengemudi",
          "Tempat bertemu pemandu")
    }
    var transferFirst: String {
        t("Откройте трансфер в программе поездки. Сверьте указанное место встречи и время подачи машины с ожидаемым временем прилёта.",
          "Find the transfer in your itinerary. Check the meeting point and compare the pickup time with your estimated arrival.",
          "Safar dasturida transferni toping. Uchrashuv joyini tekshiring va mashina kelish vaqtini reysning kutilgan qo‘nish vaqti bilan solishtiring.",
          "Сафар дастурида трансферни топинг. Учрашув жойини текширинг ва машина келиш вақтини рейснинг кутилган қўниш вақти билан солиштиринг.",
          "افتح خدمة النقل في برنامج الرحلة. راجع مكان اللقاء وقارن موعد وصول السيارة بموعد وصول طائرتك المتوقع.",
          "Programda transferi bulun. Buluşma noktasını kontrol edin ve araç saatini tahmini varış saatinizle karşılaştırın.",
          "Buka penjemputan di jadwal perjalanan. Periksa titik temu dan bandingkan waktu penjemputan dengan perkiraan waktu tiba pesawat.",
          "Buka butiran pengangkutan dalam jadual. Semak tempat pertemuan dan bandingkan waktu jemputan dengan anggaran waktu ketibaan pesawat.")
    }
    var transferNext: String {
        t("Если рейс задержали или место не указано, попросите поддержку подтвердить время и точку встречи. Подсказка о задержке не переносит трансфер автоматически.",
          "If the flight is delayed or the location is missing, ask support to confirm where and when to meet. A delay alert does not reschedule your ride.",
          "Reys kechiksa yoki joy ko‘rsatilmasa, yordam xizmatidan uchrashuv vaqti va joyini tasdiqlashni so‘rang. Kechikish haqidagi xabar transfer vaqtini o‘zgartirmaydi.",
          "Рейс кечикса ёки жой кўрсатилмаса, ёрдам хизматидан учрашув вақти ва жойини тасдиқлашни сўранг. Кечикиш ҳақидаги хабар трансфер вақтини ўзгартирмайди.",
          "إذا تأخرت الرحلة أو لم يُذكر المكان فاطلب من الدعم تأكيد موعد اللقاء ومكانه. تنبيه التأخير لا يغيّر موعد السيارة تلقائيًا.",
          "Uçuş gecikirse veya yer belirtilmemişse destekten buluşma yerini ve saatini doğrulamasını isteyin. Gecikme uyarısı araç saatini otomatik değiştirmez.",
          "Jika penerbangan terlambat atau lokasi belum tertera, minta dukungan memastikan waktu dan tempat bertemu. Pemberitahuan keterlambatan tidak mengubah jadwal penjemputan secara otomatis.",
          "Jika penerbangan tertunda atau tempat tidak dinyatakan, minta pasukan sokongan mengesahkan masa dan tempat pertemuan. Makluman kelewatan tidak mengubah waktu jemputan secara automatik.")
    }
    var transferSource: String {
        t("Программа поездки и подсказки о трансфере",
          "Itinerary and transfer alerts",
          "Safar dasturi va transfer xabarlari",
          "Сафар дастури ва трансфер хабарлари",
          "برنامج الرحلة وتنبيهات النقل",
          "Seyahat programı ve transfer uyarıları",
          "Jadwal perjalanan dan pemberitahuan penjemputan",
          "Jadual perjalanan dan makluman jemputan")
    }
    var support: String {
        t("Как обратиться в поддержку",
          "How to contact support",
          "Yordam xizmatiga murojaat",
          "Ёрдам хизматига мурожаат",
          "كيف تتواصل مع الدعم",
          "Destekle iletişim",
          "Cara menghubungi dukungan",
          "Cara menghubungi pasukan sokongan")
    }
    var supportFirst: String {
        t("В «Поддержке» выберите нужную поездку. Коротко опишите, что изменилось и какая помощь нужна. Например, «Рейс задерживается. Водитель сможет подождать?»",
          "In Support, select your trip. Briefly describe the change and what you need. For example, “My flight is delayed. Can the driver wait?”",
          "Yordam bo‘limida safarni tanlang. Nima o‘zgargani va qanday yordam kerakligini qisqa yozing. Masalan, «Reys kechikyapti. Haydovchi kutib tura oladimi?»",
          "Ёрдам бўлимида сафарни танланг. Нима ўзгаргани ва қандай ёрдам кераклигини қисқа ёзинг. Масалан, «Рейс кечикяпти. Ҳайдовчи кутиб тура оладими?»",
          "اختر رحلتك في قسم الدعم. اشرح باختصار ما تغيّر وما تحتاج إليه. مثلًا «تأخرت رحلتي. هل يمكن للسائق انتظاري؟»",
          "Destek bölümünde seyahatinizi seçin. Neyin değiştiğini ve neye ihtiyacınız olduğunu kısaca yazın. Örneğin «Uçağım gecikti. Sürücü beni bekleyebilir mi?»",
          "Di Dukungan, pilih perjalanan Anda. Jelaskan perubahan dan bantuan yang diperlukan secara singkat. Misalnya, “Pesawat saya terlambat. Bisakah pengemudi menunggu?”",
          "Dalam Sokongan, pilih perjalanan anda. Terangkan perubahan dan bantuan yang diperlukan secara ringkas. Contohnya, “Penerbangan saya tertunda. Bolehkah pemandu menunggu?”")
    }
    var supportNext: String {
        t("Проверьте черновик перед отправкой. Удалите лишние личные данные. В демонстрационной поездке черновик остаётся на устройстве.",
          "Review the draft before sending. Remove unnecessary personal details. For a demo trip the draft stays on your device.",
          "Yuborishdan oldin matnni tekshiring. Ortiqcha shaxsiy ma’lumotlarni olib tashlang. Sinov safarida qoralama qurilmada qoladi.",
          "Юборишдан олдин матнни текширинг. Ортиқча шахсий маълумотларни олиб ташланг. Синов сафарида қоралама қурилмада қолади.",
          "راجع المسودة قبل الإرسال واحذف البيانات الشخصية غير الضرورية. في الرحلة التجريبية تبقى المسودة على جهازك.",
          "Göndermeden önce taslağı kontrol edin. Gereksiz kişisel bilgileri silin. Deneme seyahatinde taslak cihazınızda kalır.",
          "Periksa draf sebelum mengirim. Hapus data pribadi yang tidak diperlukan. Untuk perjalanan demo, draf tetap di perangkat Anda.",
          "Semak draf sebelum menghantar. Padam maklumat peribadi yang tidak diperlukan. Untuk perjalanan demo, draf kekal pada peranti anda.")
    }
    var careSource: String {
        t("Чат с поддержкой",
          "Support chat",
          "Yordam chati",
          "Ёрдам чати",
          "محادثة الدعم",
          "Destek sohbeti",
          "Obrolan dukungan",
          "Sembang sokongan")
    }
    var rituals: String {
        t("Обряды умры и разрешение",
          "Umrah rituals and permit",
          "Umra amallari va ruxsatnoma",
          "Умра амаллари ва рухсатнома",
          "مناسك العمرة والتصريح",
          "Umre ibadetleri ve izin",
          "Manasik dan izin umrah",
          "Manasik dan permit umrah")
    }
    var ritualsFirst: String {
        t("В руководстве Nusuk можно заранее ознакомиться с этапами умры, от ихрама до завершения обрядов. С личным вопросом об их исполнении обратитесь к квалифицированному наставнику.",
          "Use the Nusuk guide to familiarise yourself with the stages of Umrah, starting with ihram. Ask a qualified religious guide about your own circumstances.",
          "Nusuk qo‘llanmasida ehromdan boshlab umra bosqichlari bilan tanishing. Shaxsiy holatingiz bo‘yicha malakali diniy ustozdan so‘rang.",
          "Nusuk қўлланмасида эҳромдан бошлаб умра босқичлари билан танишинг. Шахсий ҳолатингиз бўйича малакали диний устоздан сўранг.",
          "تعرّف على مراحل العمرة بدءًا من الإحرام في دليل نسك. استشر مرشدًا شرعيًا مؤهلًا في المسائل التي تخص حالتك.",
          "Nusuk rehberinde ihramdan başlayarak umrenin aşamalarını inceleyin. Kendi durumunuzla ilgili soruları yetkin bir din görevlisine danışın.",
          "Pelajari tahapan umrah mulai dari ihram di panduan Nusuk. Untuk keadaan pribadi, tanyakan kepada pembimbing ibadah yang kompeten.",
          "Pelajari peringkat umrah bermula dengan ihram dalam panduan Nusuk. Rujuk pembimbing agama yang berkelayakan untuk situasi peribadi anda.")
    }
    var ritualsNext: String {
        t("Актуальные условия и доступные даты разрешения проверьте в Nusuk. В памятке нет доступа к Вашим разрешениям и свободным местам.",
          "Check Nusuk for current permit requirements and available dates. This guide cannot access your permits or live availability.",
          "Amaldagi talablar va bo‘sh sanalarni Nusuk orqali tekshiring. Bu qo‘llanma ruxsatnomalaringizni ham, bo‘sh joylarni ham ko‘ra olmaydi.",
          "Амалдаги талаблар ва бўш саналарни Nusuk орқали текширинг. Бу қўлланма рухсатномаларингизни ҳам, бўш жойларни ҳам кўра олмайди.",
          "تحقق في نسك من شروط التصريح الحالية والمواعيد المتاحة. لا يطّلع هذا الدليل على تصاريحك أو المواعيد الشاغرة.",
          "Güncel izin koşullarını ve uygun tarihleri Nusuk üzerinden kontrol edin. Bu rehber izinlerinize veya boş saatlere erişemez.",
          "Periksa syarat izin terbaru dan tanggal yang tersedia di Nusuk. Panduan ini tidak dapat mengakses izin Anda atau ketersediaan saat ini.",
          "Semak syarat permit terkini dan tarikh yang tersedia di Nusuk. Panduan ini tidak dapat mengakses permit anda atau kekosongan semasa.")
    }
    var journeyLink: String {
        t("Nusuk · Этапы умры",
          "Nusuk · Umrah guide",
          "Nusuk · Umra bosqichlari",
          "Nusuk · Умра босқичлари",
          "نسك · مراحل العمرة",
          "Nusuk · Umre rehberi",
          "Nusuk · Panduan umrah",
          "Nusuk · Panduan umrah")
    }
    var permitLink: String {
        t("Nusuk · Разрешение на умру",
          "Nusuk · Umrah permit",
          "Nusuk · Umra ruxsatnomasi",
          "Nusuk · Умра рухсатномаси",
          "نسك · تصريح العمرة",
          "Nusuk · Umre izni",
          "Nusuk · Izin umrah",
          "Nusuk · Permit umrah")
    }
    var visa: String {
        t("Виза и условия въезда",
          "Visa and entry requirements",
          "Viza va kirish talablari",
          "Виза ва кириш талаблари",
          "التأشيرة وشروط الدخول",
          "Vize ve giriş koşulları",
          "Visa dan persyaratan masuk",
          "Visa dan syarat kemasukan")
    }
    var visaFirst: String {
        t("Для туристической электронной визы проверьте условия на портале Saudi eVisa. Учитывайте гражданство, тип паспорта, цель и даты поездки.",
          "For a tourist eVisa, check the Saudi eVisa portal. Consider your nationality, passport type, purpose and travel dates.",
          "Elektron turistik viza shartlarini Saudi eVisa portalida tekshiring. Fuqarolik, pasport turi, safar maqsadi va sanalarini hisobga oling.",
          "Электрон туристик виза шартларини Saudi eVisa порталида текширинг. Фуқаролик, паспорт тури, сафар мақсади ва саналарини ҳисобга олинг.",
          "لتأشيرة السياحة الإلكترونية راجع شروط بوابة التأشيرة السياحية السعودية. ضع في الحسبان جنسيتك ونوع جوازك وغرض الرحلة وتواريخها.",
          "Turist e-Vizesi için Saudi eVisa portalındaki şartları inceleyin. Vatandaşlığınızı, pasaport türünü, seyahat amacını ve tarihlerini dikkate alın.",
          "Untuk visa wisata elektronik, periksa syarat di portal Saudi eVisa. Perhatikan kewarganegaraan, jenis paspor, tujuan, dan tanggal perjalanan.",
          "Untuk visa pelancong elektronik, semak syarat di portal Saudi eVisa. Ambil kira kewarganegaraan, jenis pasport, tujuan dan tarikh perjalanan.")
    }
    var visaNext: String {
        t("Памятка не определяет право на въезд. По другой визе или при сомнениях уточните требования у консульства Саудовской Аравии.",
          "This guide cannot determine whether you can enter the country. If you have a different visa or are unsure, check with a Saudi consulate.",
          "Qo‘llanma kirish huquqini aniqlamaydi. Viza turi boshqa bo‘lsa yoki savol tug‘ilsa, Saudiya Arabistoni konsulligiga murojaat qiling.",
          "Қўлланма кириш ҳуқуқини аниқламайди. Виза тури бошқа бўлса ёки савол туғилса, Саудия Арабистони консуллигига мурожаат қилинг.",
          "لا يحدّد هذا الدليل أهليتك للدخول. إذا كانت تأشيرتك من نوع آخر أو كانت لديك شكوك فاستفسر من القنصلية السعودية.",
          "Bu rehber ülkeye girip giremeyeceğinizi belirleyemez. Farklı bir vizeniz varsa veya emin değilseniz Suudi Arabistan Konsolosluğuna danışın.",
          "Panduan ini tidak menentukan izin masuk Anda. Jika visa Anda berbeda atau Anda ragu, hubungi konsulat Arab Saudi.",
          "Panduan ini tidak menentukan kelayakan masuk anda. Jika jenis visa anda berbeza atau anda ragu-ragu, hubungi konsulat Arab Saudi.")
    }
}
#endif
