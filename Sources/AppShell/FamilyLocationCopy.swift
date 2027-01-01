import Foundation

struct FamilyLocationCopy {
    let language: AppSettingsStore.Language

    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String,
                   _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var title: String {
        t("Передача геопозиции", "Location sharing", "Joylashuvni ulashish", "Жойлашувни улашиш",
          "مشاركة الموقع", "Konum paylaşımı", "Berbagi lokasi", "Perkongsian lokasi")
    }
    var share: String {
        t("Передавать геопозицию…", "Share location for…", "Muddatni tanlash…", "Муддатни танлаш…",
          "مشاركة الموقع لمدة…", "Paylaşım süresi seç…", "Bagikan lokasi selama…", "Kongsi lokasi selama…")
    }
    var start: String {
        t("Начать передачу", "Start sharing", "Ulashishni boshlash", "Улашишни бошлаш",
          "بدء المشاركة", "Paylaşımı başlat", "Mulai berbagi", "Mulakan perkongsian")
    }
    var stop: String {
        t("Остановить передачу", "Stop sharing", "Ulashishni to‘xtatish", "Улашишни тўхтатиш",
          "إيقاف المشاركة", "Paylaşımı durdur", "Hentikan berbagi", "Hentikan perkongsian")
    }
    var period: String {
        t("Длительность", "Duration", "Davomiyligi", "Давомийлиги",
          "المدة", "Süre", "Durasi", "Tempoh")
    }
    func duration(_ length: FamilyLocationLength) -> String {
        switch length {
        case .hour: return t("1 час", "1 hour", "1 soat", "1 соат", "ساعة", "1 saat", "1 jam", "1 jam")
        case .eightHours: return t("8 часов", "8 hours", "8 soat", "8 соат", "٨ ساعات", "8 saat", "8 jam", "8 jam")
        case .day: return FamilyDuration.day.title(language)
        }
    }
    func until(_ date: Date) -> String {
        let prefix = t("До", "Until", "Tugashi", "Тугаши", "حتى", "Bitiş", "Hingga", "Sehingga")
        return prefix + " " + FamilySenderCopy(language: language).deadlineLabel(date.timeIntervalSince1970 * 1_000)
    }
    func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle.dateTime.hour().minute().locale(Locale(identifier: language.localeIdentifier)))
    }
    var background: String {
        t("Продолжать в фоне", "Continue in background", "Fonda davom ettirish", "Фонда давом эттириш",
          "المتابعة في الخلفية", "Arka planda devam et", "Lanjutkan di latar belakang", "Teruskan di latar belakang")
    }
    var backgroundHint: String {
        t("iOS покажет индикатор геопозиции. В фоне возможны перерывы. Если закрыть приложение принудительно, передача прекратится.",
          "iOS will show a location indicator. Background updates can pause. Force-quitting the app stops updates.",
          "iOS joylashuv belgisini ko‘rsatadi. Fonda uzilishlar bo‘lishi mumkin. Ilovani majburan yopish uzatishni to‘xtatadi.",
          "iOS жойлашув белгисини кўрсатади. Фонда узилишлар бўлиши мумкин. Иловани мажбуран ёпиш узатишни тўхтатади.",
          "سيظهر مؤشر الموقع في iOS. قد تتوقف التحديثات مؤقتًا في الخلفية، وتتوقف عند إغلاق التطبيق بالقوة.",
          "iOS konum göstergesini açar. Arka planda kesintiler olabilir. Uygulamayı zorla kapatmak paylaşımı durdurur.",
          "iOS menampilkan indikator lokasi. Pembaruan di latar belakang dapat terjeda. Menutup paksa aplikasi menghentikan pembaruan.",
          "iOS memaparkan penunjuk lokasi. Kemas kini di latar belakang boleh terhenti seketika. Menutup aplikasi secara paksa menghentikan kemas kini.")
    }
    var foregroundHint: String {
        t("Передача остановится, когда приложение уйдёт в фон.",
          "Sharing stops when the app goes into the background.",
          "Ilova fon rejimiga o‘tsa, ulashish to‘xtaydi.", "Илова фон режимига ўтса, улашиш тўхтайди.",
          "تتوقف المشاركة عند انتقال التطبيق إلى الخلفية.", "Uygulama arka plana geçtiğinde paylaşım durur.",
          "Berbagi berhenti saat aplikasi masuk ke latar belakang.", "Perkongsian berhenti apabila aplikasi beralih ke latar belakang.")
    }
    var live: String {
        t("Геопозиция передаётся", "Sharing your location", "Joylashuv ulashilmoqda", "Жойлашув улашилмоқда",
          "تتم مشاركة موقعك", "Konumun paylaşılıyor", "Lokasi sedang dibagikan", "Lokasi sedang dikongsi")
    }
    var lastSent: String {
        t("Последняя точка", "Last location sent", "So‘nggi nuqta", "Сўнгги нуқта",
          "آخر موقع أُرسل", "Son gönderilen konum", "Lokasi terakhir dikirim", "Lokasi terakhir dihantar")
    }
    var locating: String {
        t("Ждём свежую геопозицию…", "Waiting for a fresh location…", "Yangi joylashuv kutilmoqda…", "Янги жойлашув кутилмоқда…",
          "بانتظار موقع محدّث…", "Yeni konum bekleniyor…", "Menunggu lokasi terbaru…", "Menunggu lokasi terkini…")
    }
    var connecting: String {
        t("Подключаемся…", "Connecting…", "Ulanmoqda…", "Уланмоқда…",
          "جارٍ الاتصال…", "Bağlanıyor…", "Menghubungkan…", "Menyambung…")
    }
    var remote: String {
        t("Сеанс открыт. С этого устройства новые точки не отправляются.",
          "A session is open. This device isn’t sending new locations.",
          "Seans ochiq. Bu qurilmadan yangi joylashuv yuborilmayapti.",
          "Сеанс очиқ. Бу қурилмадан янги жойлашув юборилмаяпти.",
          "هناك جلسة مفتوحة. لا يرسل هذا الجهاز مواقع جديدة.",
          "Bir oturum açık. Bu cihaz yeni konum göndermiyor.",
          "Sesi terbuka. Perangkat ini tidak mengirim lokasi baru.",
          "Sesi masih terbuka. Peranti ini tidak menghantar lokasi baharu.")
    }
    var confirmingStop: String {
        t("Ждём подтверждения остановки. Пока нет связи, близкий может видеть последнюю точку.",
          "Waiting for stop confirmation. Your last location may stay visible while offline.",
          "To‘xtash tasdiqlanishi kutilmoqda. Aloqa bo‘lmasa, oxirgi joylashuv ko‘rinishi mumkin.",
          "Тўхташ тасдиқланиши кутилмоқда. Алоқа бўлмаса, охирги жойлашув кўриниши мумкин.",
          "بانتظار تأكيد الإيقاف. قد يظل آخر موقع ظاهرًا إذا انقطع الاتصال.",
          "Durdurma onayı bekleniyor. Bağlantı yokken son konum görünebilir.",
          "Menunggu konfirmasi penghentian. Lokasi terakhir mungkin masih terlihat saat luring.",
          "Menunggu pengesahan pemberhentian. Lokasi terakhir mungkin masih kelihatan semasa di luar talian.")
    }
    var delayed: String {
        t("Есть перерыв. Если обновлений не будет 5 минут, передача остановится.",
          "Updates interrupted. Sharing stops after 5 minutes without a successful update.",
          "Uzilish bor. 5 daqiqa yangilanmasa, ulashish to‘xtaydi.",
          "Узилиш бор. 5 дақиқа янгиланмаса, улашиш тўхтайди.",
          "انقطعت التحديثات. تتوقف المشاركة إذا لم يتم التحديث خلال ٥ دقائق.",
          "Güncellemeler kesildi. 5 dakika güncelleme olmazsa paylaşım durur.",
          "Pembaruan terputus. Berbagi berhenti setelah 5 menit tanpa pembaruan.",
          "Kemas kini terganggu. Perkongsian berhenti selepas 5 minit tanpa kemas kini.")
    }
    var timeout: String {
        t("Не удалось обновить геопозицию. Передача остановлена.", "Location couldn’t update. Sharing stopped.",
          "Joylashuv yangilanmadi. Ulashish to‘xtadi.", "Жойлашув янгиланмади. Улашиш тўхтади.",
          "تعذّر تحديث الموقع. توقفت المشاركة.", "Konum güncellenemedi. Paylaşım durdu.",
          "Lokasi gagal diperbarui. Berbagi dihentikan.", "Lokasi gagal dikemas kini. Perkongsian dihentikan.")
    }
    var interrupted: String {
        t("iOS приостановила обновления. Чтобы продолжить, снова включите передачу.",
          "iOS paused updates. Restart sharing to continue.",
          "iOS yangilashni to‘xtatdi. Davom etish uchun ulashishni qayta yoqing.",
          "iOS янгилашни тўхтатди. Давом этиш учун улашишни қайта ёқинг.",
          "أوقف iOS التحديثات مؤقتًا. أعد تشغيل المشاركة للمتابعة.",
          "iOS güncellemeleri duraklattı. Devam etmek için paylaşımı yeniden başlatın.",
          "iOS menjeda pembaruan. Mulai berbagi lagi untuk melanjutkan.",
          "iOS menjeda kemas kini. Mulakan semula perkongsian untuk meneruskan.")
    }
    var denied: String {
        t("Разрешите геопозицию в настройках iOS, чтобы начать передачу.",
          "Allow location in iOS Settings to start sharing.",
          "Ulashishni boshlash uchun iOS sozlamalarida joylashuvga ruxsat bering.",
          "Улашишни бошлаш учун iOS созламаларида жойлашувга рухсат беринг.",
          "اسمح بالوصول إلى الموقع في إعدادات iOS لبدء المشاركة.",
          "Paylaşımı başlatmak için iOS ayarlarında konum izni verin.",
          "Izinkan lokasi di pengaturan iOS untuk mulai berbagi.",
          "Benarkan lokasi dalam tetapan iOS untuk mula berkongsi.")
    }
    var settings: String {
        t("Открыть настройки", "Open Settings", "Sozlamalarni ochish", "Созламаларни очиш",
          "فتح الإعدادات", "Ayarları aç", "Buka pengaturan", "Buka tetapan")
    }
    var refresh: String {
        t("Обновить сейчас", "Update now", "Hozir yangilash", "Ҳозир янгилаш",
          "التحديث الآن", "Şimdi güncelle", "Perbarui sekarang", "Kemas kini sekarang")
    }
    var refreshAsked: String {
        t("Близкий просит обновить геопозицию", "Your loved one asked for a location update",
          "Yaqiningiz joylashuvni yangilashingizni so‘radi", "Яқинингиз жойлашувни янгилашингизни сўради",
          "يطلب قريبك تحديث موقعك", "Yakının konum güncellemesi istedi",
          "Orang terdekat meminta pembaruan lokasi", "Orang tersayang meminta kemas kini lokasi")
    }
    var checkIn: String {
        t("Всё хорошо?", "Are you OK?", "Hammasi joyidami?", "Ҳаммаси жойидами?",
          "هل أنت بخير؟", "İyi misin?", "Apa Anda baik-baik saja?", "Anda okey?")
    }
    var dismiss: String {
        t("Закрыть без ответа", "Dismiss without replying", "Javobsiz yopish", "Жавобсиз ёпиш",
          "إغلاق دون رد", "Yanıtlamadan kapat", "Tutup tanpa membalas", "Tutup tanpa membalas")
    }
}
