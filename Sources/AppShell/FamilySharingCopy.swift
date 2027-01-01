import Foundation

extension FamilyRight {
    func title(_ language: AppSettingsStore.Language) -> String {
        let t = FamilySharingCopy(language: language).text
        switch self {
        case .sharedTrip: return t("Показывать, с кем я еду", "Show who I travel with", "Kim bilan ketayotganimni ko‘rsatish", "Ким билан кетаётганимни кўрсатиш", "إظهار من يسافر معي", "Birlikte seyahat ettiklerimi göster", "Tampilkan teman perjalanan saya", "Tunjukkan teman perjalanan saya")
        case .status: return t("Статус бронирования", "Booking status", "Bron holati", "Брон ҳолати", "حالة الحجز", "Rezervasyon durumu", "Status pemesanan", "Status tempahan")
        case .route: return t("Маршрут и даты", "Itinerary and dates", "Yo‘nalish va sanalar", "Йўналиш ва саналар", "مسار الرحلة وتواريخها", "Rota ve tarihler", "Rute dan tanggal", "Laluan dan tarikh")
        case .pastEvents: return t("Прошедшие события", "Past events", "O‘tgan voqealar", "Ўтган воқеалар", "الأحداث السابقة", "Geçmiş etkinlikler", "Peristiwa sebelumnya", "Peristiwa lepas")
        case .nextEvents: return t("Ближайшие события", "Upcoming events", "Yaqin voqealar", "Яқин воқеалар", "الأحداث القادمة", "Yaklaşan etkinlikler", "Acara mendatang", "Acara akan datang")
        case .flights: return t("Авиарейсы", "Flights", "Parvozlar", "Парвозлар", "الرحلات الجوية", "Uçuşlar", "Penerbangan", "Penerbangan")
        case .hotels: return t("Отели", "Hotels", "Mehmonxonalar", "Меҳмонхоналар", "الفنادق", "Oteller", "Hotel", "Hotel")
        case .transfers: return t("Трансферы", "Transfers", "Transferlar", "Трансферлар", "التنقلات", "Transferler", "Antar jemput", "Pengangkutan")
        case .guide: return t("Гид", "Guide", "Gid", "Гид", "المرشد", "Rehber", "Pemandu", "Pemandu")
        case .extras: return t("Дополнительные услуги", "Extra services", "Qo‘shimcha xizmatlar", "Қўшимча хизматлар", "الخدمات الإضافية", "Ek hizmetler", "Layanan tambahan", "Perkhidmatan tambahan")
        case .total: return t("Общая стоимость", "Total price", "Umumiy narx", "Умумий нарх", "التكلفة الإجمالية", "Toplam ücret", "Biaya total", "Jumlah harga")
        case .breakdown: return t("Стоимость по услугам", "Price breakdown", "Xizmatlar narxi", "Хизматлар нархи", "تكلفة كل خدمة", "Hizmet ücretleri", "Rincian biaya", "Pecahan harga")
        case .location: return t("Последняя геопозиция", "Last known location", "Oxirgi joylashuv", "Охирги жойлашув", "آخر موقع معروف", "Bilinen son konum", "Lokasi terakhir", "Lokasi terakhir")
        case .refreshLocation: return t("Запрос обновления позиции", "Location update requests", "Joylashuvni yangilash so‘rovi", "Жойлашувни янгилаш сўрови", "طلب تحديث الموقع", "Konum güncelleme isteği", "Permintaan pembaruan lokasi", "Permintaan kemas kini lokasi")
        case .history: return t("История за 24 часа", "24-hour location history", "24 soatlik tarix", "24 соатлик тарих", "سجل آخر ٢٤ ساعة", "24 saatlik konum geçmişi", "Riwayat lokasi 24 jam", "Sejarah lokasi 24 jam")
        case .battery: return t("Заряд устройства", "Battery level", "Qurilma quvvati", "Қурилма қуввати", "مستوى البطارية", "Pil seviyesi", "Daya baterai", "Paras bateri")
        case .arrivals: return t("Оповещения о прибытии", "Arrival alerts", "Yetib kelish xabarlari", "Етиб келиш хабарлари", "تنبيهات الوصول", "Varış uyarıları", "Pemberitahuan kedatangan", "Makluman ketibaan")
        case .signals: return t("Сообщения о самочувствии", "Wellbeing updates", "Ahvol haqida xabarlar", "Аҳвол ҳақида хабарлар", "رسائل طمأنة", "Durum bildirimleri", "Kabar kondisi", "Berita keadaan diri")
        case .checkIn: return t("Вопрос «Всё хорошо?»", "“Are you OK?” requests", "«Hammasi joyidami?» so‘rovi", "«Ҳаммаси жойидами?» сўрови", "السؤال «هل أنت بخير؟»", "«İyi misin?» sorusu", "Pertanyaan “Baik-baik saja?”", "Pertanyaan “Anda okey?”")
        case .call: return t("Звонки", "Calls", "Qo‘ng‘iroqlar", "Қўнғироқлар", "المكالمات", "Aramalar", "Panggilan", "Panggilan")
        case .message: return t("Сообщения", "Messages", "Xabarlar", "Хабарлар", "الرسائل", "Mesajlar", "Pesan", "Mesej")
        case .notifications: return t("Уведомления о событиях", "Event notifications", "Voqealar haqida bildirishnomalar", "Воқеалар ҳақида билдиришномалар", "إشعارات الأحداث", "Etkinlik bildirimleri", "Notifikasi acara", "Pemberitahuan acara")
        case .saveTemplate: return t("Сохранение шаблона", "Save a template", "Andozani saqlash", "Андозани сақлаш", "حفظ نموذج", "Şablonu kaydetme", "Simpan templat", "Simpan templat")
        case .repeatTrip: return t("Планирование похожей поездки", "Plan a similar trip", "O‘xshash safarni rejalash", "Ўхшаш сафарни режалаш", "تخطيط رحلة مشابهة", "Benzer seyahat planlama", "Rencanakan perjalanan serupa", "Rancang perjalanan serupa")
        case .summary: return t("Итоги после поездки", "Post-trip summary", "Safardan keyingi yakunlar", "Сафардан кейинги якунлар", "ملخص بعد الرحلة", "Seyahat sonrası özet", "Ringkasan setelah perjalanan", "Ringkasan selepas perjalanan")
        }
    }
}

extension FamilyDuration {
    func title(_ language: AppSettingsStore.Language) -> String {
        let t = FamilySharingCopy(language: language).text
        switch self {
        case .day: return t("24 часа", "24 hours", "24 soat", "24 соат", "٢٤ ساعة", "24 saat", "24 jam", "24 jam")
        case .week: return t("7 дней", "7 days", "7 kun", "7 кун", "٧ أيام", "7 gün", "7 hari", "7 hari")
        case .trip: return t("До конца поездки", "Until the trip ends", "Safar oxirigacha", "Сафар охиригача", "حتى نهاية الرحلة", "Seyahat sonuna kadar", "Sampai perjalanan berakhir", "Sehingga perjalanan tamat")
        }
    }
}

enum FamilySharingGroup: CaseIterable, Hashable {
    case journey, components, costs, position, contact, package

    var rights: [FamilyRight] {
        switch self {
        case .journey: return [.status, .route, .sharedTrip, .pastEvents, .nextEvents, .notifications]
        case .components: return [.flights, .hotels, .transfers, .guide, .extras]
        case .costs: return [.total, .breakdown]
        case .position: return [.location, .refreshLocation, .history, .battery, .arrivals]
        case .contact: return [.signals, .checkIn, .call, .message]
        case .package: return [.saveTemplate, .repeatTrip, .summary]
        }
    }

    var symbol: String {
        switch self {
        case .journey: return "calendar"
        case .components: return "suitcase"
        case .costs: return "creditcard"
        case .position: return "location"
        case .contact: return "bubble.left"
        case .package: return "bookmark"
        }
    }

    func title(_ language: AppSettingsStore.Language) -> String {
        let t = FamilySharingCopy(language: language).text
        switch self {
        case .journey: return t("Поездка и события", "Trip and events", "Safar va voqealar", "Сафар ва воқеалар", "الرحلة والأحداث", "Seyahat ve etkinlikler", "Perjalanan dan acara", "Perjalanan dan acara")
        case .components: return t("Состав пакета", "Package details", "Paket tarkibi", "Пакет таркиби", "محتويات الباقة", "Paket içeriği", "Isi paket", "Kandungan pakej")
        case .costs: return t("Стоимость", "Price", "Narx", "Нарх", "التكلفة", "Fiyat", "Harga", "Harga")
        case .position: return t("Геопозиция", "Location", "Joylashuv", "Жойлашув", "الموقع", "Konum", "Lokasi", "Lokasi")
        case .contact: return t("Связь", "Contact", "Aloqa", "Алоқа", "التواصل", "İletişim", "Komunikasi", "Hubungan")
        case .package: return t("Повтор и итоги", "Reuse and summary", "Takrorlash va yakunlar", "Такрорлаш ва якунлар", "التكرار والملخص", "Tekrar ve özet", "Pengulangan dan ringkasan", "Pengulangan dan ringkasan")
        }
    }
}

struct FamilySharingCopy {
    let language: AppSettingsStore.Language

    func text(_ ru: String, _ en: String, _ uz: String, _ cy: String, _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var permissions: String { text("Разрешения", "Permissions", "Ruxsatlar", "Рухсатлар", "الأذونات", "İzinler", "Izin", "Kebenaran") }
    var edit: String { text("Изменить доступ", "Edit access", "Ruxsatni o‘zgartirish", "Рухсатни ўзгартириш", "تعديل الوصول", "Erişimi düzenle", "Ubah akses", "Ubah akses") }
    var review: String { text("Что увидит близкий", "What your loved one will see", "Yaqiningiz nimani ko‘radi", "Яқинингиз нимани кўради", "ما سيراه قريبك", "Yakınınız ne görecek?", "Yang akan dilihat orang terdekat", "Yang dapat dilihat orang tersayang") }
    var shared: String { text("Что Вы увидите", "What you’ll see", "Siz nimani ko‘rasiz", "Сиз нимани кўрасиз", "ما ستراه", "Neler göreceksiniz?", "Yang akan Anda lihat", "Yang akan anda lihat") }
    var duration: String { text("Срок доступа", "Access period", "Ruxsat muddati", "Рухсат муддати", "مدة الوصول", "Erişim süresi", "Masa akses", "Tempoh akses") }
    var validUntil: String { text("Доступ до", "Access until", "Ruxsat muddati", "Рухсат муддати", "الوصول حتى", "Erişim sonu", "Akses sampai", "Akses sehingga") }
    var next: String { text("Продолжить", "Continue", "Davom etish", "Давом этиш", "متابعة", "Devam et", "Lanjutkan", "Teruskan") }
    var preview: String { text("Предпросмотр", "Preview", "Oldindan ko‘rish", "Олдиндан кўриш", "معاينة", "Önizleme", "Pratinjau", "Pratonton") }
    var back: String { text("Назад", "Back", "Orqaga", "Орқага", "رجوع", "Geri", "Kembali", "Kembali") }
    var save: String { text("Сохранить изменения", "Save changes", "O‘zgarishlarni saqlash", "Ўзгаришларни сақлаш", "حفظ التغييرات", "Değişiklikleri kaydet", "Simpan perubahan", "Simpan perubahan") }
    var alias: String { text("Имя для Вас (необязательно)", "Private name (optional)", "Siz uchun ism (ixtiyoriy)", "Сиз учун исм (ихтиёрий)", "اسم خاص بك (اختياري)", "Size özel isim (isteğe bağlı)", "Nama pribadi (opsional)", "Nama peribadi (pilihan)") }
    var pause: String { text("Приостановить доступ", "Pause access", "Ruxsatni to‘xtatib turish", "Рухсатни тўхтатиб туриш", "إيقاف الوصول مؤقتًا", "Erişimi duraklat", "Jeda akses", "Jeda akses") }
    var resume: String { text("Возобновить доступ", "Resume access", "Ruxsatni davom ettirish", "Рухсатни давом эттириш", "استئناف الوصول", "Erişimi sürdür", "Lanjutkan akses", "Sambung akses") }
    var paused: String { text("Доступ приостановлен", "Access paused", "Ruxsat vaqtincha to‘xtatilgan", "Рухсат вақтинча тўхтатилган", "الوصول متوقف مؤقتًا", "Erişim duraklatıldı", "Akses dijeda", "Akses dijeda") }
    var pauseLocation: String { text("Скрыть геопозицию", "Pause location sharing", "Joylashuvni yashirish", "Жойлашувни яшириш", "إيقاف مشاركة الموقع مؤقتًا", "Konum paylaşımını duraklat", "Jeda berbagi lokasi", "Jeda perkongsian lokasi") }
    var resumeLocation: String { text("Вернуть доступ к геопозиции", "Resume location access", "Joylashuvga qayta ruxsat berish", "Жойлашувга қайта рухсат бериш", "استئناف الوصول للموقع", "Konum erişimini sürdür", "Pulihkan akses lokasi", "Sambung akses lokasi") }
    var locationPaused: String { text("Геопозиция скрыта", "Location paused", "Joylashuv yashirilgan", "Жойлашув яширилган", "الموقع مخفي مؤقتًا", "Konum gizli", "Lokasi dijeda", "Lokasi dijeda") }
    var retry: String { text("Повторить", "Retry", "Qayta urinish", "Қайта уриниш", "أعد المحاولة", "Yeniden dene", "Coba lagi", "Cuba lagi") }
    var pending: String {
        text("Закрытие доступа пока не подтверждено. Повторим при подключении.",
             "Revocation is not confirmed yet. We’ll retry when connected.",
             "Bekor qilish hali tasdiqlanmadi. Aloqa tiklanganda qayta urinamiz.",
             "Бекор қилиш ҳали тасдиқланмади. Алоқа тикланганда қайта уринамиз.",
             "لم يتأكد إلغاء الوصول بعد. سنحاول مجددًا عند الاتصال.",
             "Erişimin iptali henüz onaylanmadı. Bağlantı gelince yeniden deneyeceğiz.",
             "Pencabutan akses belum dikonfirmasi. Kami akan mencoba lagi saat terhubung.",
             "Pembatalan akses belum disahkan. Kami akan cuba lagi apabila bersambung.")
    }
    var changed: String {
        text("Разрешения изменились. Проверьте их ещё раз.", "Permissions changed. Please review them again.",
             "Ruxsatlar o‘zgardi. Qayta tekshiring.", "Рухсатлар ўзгарди. Қайта текширинг.",
             "تغيّرت الأذونات. يرجى مراجعتها مجددًا.", "İzinler değişti. Tekrar inceleyin.",
             "Izin berubah. Periksa kembali.", "Kebenaran berubah. Sila semak semula.")
    }
    var empty: String {
        text("Выберите хотя бы одно разрешение.", "Select at least one permission.",
             "Kamida bitta ruxsat tanlang.", "Камида битта рухсат танланг.",
             "اختر إذنًا واحدًا على الأقل.", "En az bir izin seçin.",
             "Pilih setidaknya satu izin.", "Pilih sekurang-kurangnya satu kebenaran.")
    }
    var periodHint: String {
        text("Срок считается с выдачи или смены срока и ограничен концом поездки.",
             "The period starts when issued or changed and cannot extend beyond the trip.",
             "Muddat berilgan yoki o‘zgartirilgan paytdan boshlanib, safar oxirigacha amal qiladi.",
             "Муддат берилган ёки ўзгартирилган пайтдан бошланиб, сафар охиригача амал қилади.",
             "تبدأ المدة عند منحها أو تغييرها ولا تتجاوز نهاية الرحلة.",
             "Süre, izin verildiğinde veya süre değiştiğinde başlar ve seyahat sonunda biter.",
             "Masa berlaku dimulai saat diberikan atau diubah dan berakhir paling lambat saat perjalanan selesai.",
             "Tempoh bermula apabila diberikan atau diubah dan tamat selewat-lewatnya pada akhir perjalanan.")
    }
    var phoneHint: String {
        text("Для звонков или SMS близкому будет виден Ваш подтверждённый номер телефона, если он доступен.",
             "For calls or SMS, your loved one can see your verified phone number if available.",
             "Qo‘ng‘iroq yoki SMS uchun yaqiningiz tasdiqlangan telefon raqamingizni ko‘radi, agar u mavjud bo‘lsa.",
             "Қўнғироқ ёки SMS учун яқинингиз тасдиқланган телефон рақамингизни кўради, агар у мавжуд бўлса.",
             "سيرى قريبك رقم هاتفك المُوثّق إن توفّر للمكالمات أو الرسائل النصية.",
             "Arama veya SMS için doğrulanmış telefon numaranız varsa yakınınız bunu görebilir.",
             "Untuk panggilan atau SMS, nomor telepon Anda yang terverifikasi akan terlihat jika tersedia.",
             "Untuk panggilan atau SMS, nombor telefon anda yang disahkan akan kelihatan jika tersedia.")
    }
    var locationHint: String {
        text("Разрешение касается только Вашей геопозиции. Передача с устройства включается отдельно.",
             "This covers only your location. Sharing from your device is enabled separately.",
             "Faqat sizning joylashuvingizga tegishli. Qurilmadan uzatish alohida yoqiladi.",
             "Фақат сизнинг жойлашувингизга тегишли. Қурилмадан узатиш алоҳида ёқилади.",
             "يخص هذا الإذن موقعك وحدك. مشاركة الموقع من الجهاز تتطلب تفعيلًا منفصلًا.",
             "Bu izin yalnızca sizin konumunuz içindir. Cihazdan paylaşım ayrıca açılır.",
             "Izin ini hanya untuk lokasi Anda. Berbagi dari perangkat diaktifkan secara terpisah.",
             "Kebenaran ini hanya untuk lokasi anda. Perkongsian daripada peranti diaktifkan berasingan.")
    }
    var historyHint: String {
        text("История хранится до 24 часов. При отзыве или завершении поездки она удаляется.",
             "History is kept for up to 24 hours and removed when access is revoked or the trip ends.",
             "Tarix 24 soatgacha saqlanadi. Ruxsat bekor qilinsa yoki safar tugasa, o‘chiriladi.",
             "Тарих 24 соатгача сақланади. Рухсат бекор қилинса ёки сафар тугаса, ўчирилади.",
             "يُحفظ السجل حتى ٢٤ ساعة ويُحذف عند إلغاء الإذن أو انتهاء الرحلة.",
             "Geçmiş en fazla 24 saat saklanır. İzin iptal edildiğinde veya seyahat bittiğinde silinir.",
             "Riwayat disimpan hingga 24 jam dan dihapus saat akses dicabut atau perjalanan berakhir.",
             "Sejarah disimpan sehingga 24 jam dan dipadam apabila akses dibatalkan atau perjalanan tamat.")
    }
    var templateHint: String {
        text("Сохранённый шаблон останется у близкого после отзыва. В нём будут только выбранные параметры без цен и личных данных.",
             "A saved template survives revocation. It contains only selected options, without prices or personal data.",
             "Ruxsat bekor qilinganda ham andoza saqlanadi. Unda faqat tanlangan parametrlar bor, narxlar va shaxsiy ma’lumotlar yo‘q.",
             "Рухсат бекор қилинганда ҳам андоза сақланади. Унда фақат танланган параметрлар бор, нархлар ва шахсий маълумотлар йўқ.",
             "يبقى النموذج المحفوظ بعد إلغاء الوصول. يضم الخيارات المحددة فقط دون أسعار أو بيانات شخصية.",
             "Kayıtlı şablon erişim iptalinden sonra da kalır. Sadece seçilen seçenekleri içerir, fiyat ve kişisel bilgi içermez.",
             "Templat tersimpan tetap ada setelah akses dicabut. Hanya opsi yang dipilih disertakan, tanpa harga atau data pribadi.",
             "Templat tersimpan kekal selepas akses ditarik balik. Hanya pilihan yang dipilih disertakan, tanpa harga atau data peribadi.")
    }
    var privacy: String {
        text("Видны имя и выбранные сведения, если они доступны. Документы и переписка всегда скрыты.",
             "Only the first name and selected details, when available, are visible. Documents and chats stay private.",
             "Faqat ism va tanlangan mavjud ma’lumotlar ko‘rinadi. Hujjatlar va yozishmalar doim yashirin.",
             "Фақат исм ва танланган мавжуд маълумотлар кўринади. Ҳужжатлар ва ёзишмалар доим яширин.",
             "يظهر الاسم الأول والمعلومات المحددة عند توفرها فقط. تظل المستندات والمحادثات خاصة.",
             "Yalnızca ad ve mevcut seçili bilgiler görünür. Belgeler ve sohbetler gizlidir.",
             "Hanya nama depan dan detail terpilih yang tersedia yang terlihat. Dokumen dan obrolan tetap pribadi.",
             "Hanya nama pertama dan maklumat terpilih yang tersedia dipaparkan. Dokumen dan perbualan kekal peribadi.")
    }
}

extension FamilySharingCopy {
    var joint: String { text("Совместная поездка", "Shared trip", "Birgalikdagi safar", "Биргаликдаги сафар", "رحلة مشتركة", "Ortak seyahat", "Perjalanan bersama", "Perjalanan bersama") }
    var personal: String {
        text("Вы можете делиться своей геопозицией и оставаться на связи. Доступ к бронированию даёт его владелец.",
             "You can share your own location and stay in touch. Only the booking owner can share booking details.",
             "O‘z joylashuvingizni ulashishingiz va aloqada qolishingiz mumkin. Bron tafsilotlarini uning egasi ulashadi.",
             "Ўз жойлашувингизни улашишингиз ва алоқада қолишингиз мумкин. Брон тафсилотларини унинг эгаси улашади.",
             "يمكنك مشاركة موقعك والبقاء على تواصل. وحده صاحب الحجز يشارك تفاصيله.",
             "Kendi konumunuzu paylaşabilir ve iletişimde kalabilirsiniz. Rezervasyon bilgilerini yalnızca sahibi paylaşabilir.",
             "Anda bisa berbagi lokasi sendiri dan tetap terhubung. Hanya pemilik pemesanan yang bisa membagikan rinciannya.",
             "Anda boleh berkongsi lokasi sendiri dan terus berhubung. Hanya pemilik tempahan boleh berkongsi butirannya.")
    }
    var whenSharing: String {
        text("Выберите отдельно для каждого близкого, что он увидит и как долго.",
             "Choose what each person can see and for how long.",
             "Har bir yaqiningiz uchun nimani va qancha vaqt ko‘rishini tanlang.",
             "Ҳар бир яқинингиз учун нимани ва қанча вақт кўришини танланг.",
             "حدّد ما يمكن لكل شخص رؤيته ومدة الوصول.",
             "Her kişinin neleri ne kadar süreyle görebileceğini seçin.",
             "Pilih apa yang bisa dilihat setiap orang dan berapa lama.",
             "Pilih perkara yang boleh dilihat oleh setiap orang dan tempohnya.")
    }
}

extension FamilySharingCopy {
    var scheduleHint: String {
        text("Для событий откройте маршрут и даты, затем выберите рейсы, отели или трансферы.",
             "To share events, include the route and dates, then select flights, hotels or transfers.",
             "Voqealar uchun yo‘nalish va sanalarni, so‘ng parvozlar, mehmonxonalar yoki transferlarni tanlang.",
             "Воқеалар учун йўналиш ва саналарни, сўнг парвозлар, меҳмонхоналар ёки трансферларни танланг.",
             "لمشاركة الأحداث، حدد المسار والتواريخ ثم اختر الرحلات الجوية أو الفنادق أو التنقلات.",
             "Etkinlikler için rota ve tarihleri, ardından uçuşları, otelleri veya transferleri seçin.",
             "Untuk berbagi acara, pilih rute dan tanggal, lalu penerbangan, hotel, atau antar jemput.",
             "Untuk berkongsi acara, pilih laluan dan tarikh, kemudian penerbangan, hotel atau pengangkutan.")
    }
    var amountHint: String {
        text("В разбивке видны только выбранные услуги. Часть сумм может быть скрыта для защиты общей стоимости.",
             "Only selected services are included. Some amounts may be hidden to protect the total.",
             "Faqat tanlangan xizmatlar ko‘rinadi. Umumiy narx sir qolishi uchun ayrim summalar yashirilishi mumkin.",
             "Фақат танланган хизматлар кўринади. Умумий нарх сир қолиши учун айрим суммалар яширилиши мумкин.",
             "تظهر الخدمات المحددة فقط. قد تُخفى بعض المبالغ لحماية الإجمالي.",
             "Yalnızca seçilen hizmetler görünür. Toplamı korumak için bazı tutarlar gizlenebilir.",
             "Hanya layanan terpilih yang terlihat. Beberapa jumlah mungkin disembunyikan untuk melindungi total.",
             "Hanya perkhidmatan terpilih dipaparkan. Sesetengah amaun mungkin disembunyikan untuk melindungi jumlah harga.")
    }
}

extension FamilySharingCopy {
    var jointConsent: String {
        text("Близкий увидит общую поездку, только если каждый участник разрешит ему это. Личные данные каждого открываются отдельно.",
             "A shared trip is shown only when each traveller allows this person to see the connection. Personal details are shared separately.",
             "Umumiy safar faqat har bir ishtirokchi ruxsat bersa ko‘rinadi. Shaxsiy ma’lumotlar alohida ulashiladi.",
             "Умумий сафар фақат ҳар бир иштирокчи рухсат берса кўринади. Шахсий маълумотлар алоҳида улашилади.",
             "لا تظهر الرحلة المشتركة إلا بموافقة كل مسافر على إظهار الصلة لهذا الشخص. تُشارك البيانات الشخصية بشكل منفصل.",
             "Ortak seyahat yalnızca her yolcu bu kişiye izin verdiğinde görünür. Kişisel bilgiler ayrı paylaşılır.",
             "Perjalanan bersama hanya terlihat bila setiap peserta mengizinkannya. Data pribadi dibagikan terpisah.",
             "Perjalanan bersama hanya dipaparkan dengan kebenaran setiap peserta. Maklumat peribadi dikongsi berasingan.")
    }
    var finished: String {
        text("Поездка завершена", "Trip completed", "Safar yakunlandi", "Сафар якунланди", "انتهت الرحلة", "Seyahat tamamlandı", "Perjalanan selesai", "Perjalanan tamat")
    }
}
