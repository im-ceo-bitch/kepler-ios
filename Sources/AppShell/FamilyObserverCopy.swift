import Foundation

/// Invitation and empty states live in the same eight-language catalogue as the
/// main client. Every string is chosen from the user's in-app language.
struct FamilyObserverCopy {
    let language: AppSettingsStore.Language

    func text(_ ru: String, _ en: String, _ uz: String, _ cy: String,
                      _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var menu: String {
        text("Меню", "Menu", "Menyu", "Меню", "القائمة", "Menü", "Menu", "Menu")
    }
    var connect: String {
        text("Подключите близкого", "Connect with a loved one", "Yaqiningizga ulaning", "Яқинингизга уланинг",
             "تواصل مع أحد أحبائك", "Yakınınıza bağlanın", "Terhubung dengan orang terdekat", "Hubungkan dengan orang tersayang")
    }
    var emptyTrips: String {
        text("Пока нет поездок", "No trips yet", "Hozircha safarlar yo‘q", "Ҳозирча сафарлар йўқ",
             "لا توجد رحلات بعد", "Henüz seyahat yok", "Belum ada perjalanan", "Belum ada perjalanan")
    }
    var tripInstructions: String {
        text("Попросите близкого поделиться поездкой в iumrah.",
             "Ask a loved one to share their trip in iumrah.",
             "Yaqiningizdan iumrah orqali safarini ulashishini so‘rang.",
             "Яқинингиздан iumrah орқали сафарини улашишини сўранг.",
             "اطلب من أحد أحبائك مشاركة رحلته عبر iumrah.",
             "Yakınınızdan seyahatini iumrah üzerinden paylaşmasını isteyin.",
             "Mintalah orang terdekat membagikan perjalanannya di iumrah.",
             "Minta orang tersayang berkongsi perjalanan melalui iumrah.")
    }
    var emptyLocations: String {
        text("Пока нет геопозиций", "No locations shared yet", "Hozircha joylashuvlar yo‘q", "Ҳозирча жойлашувлар йўқ",
             "لم تتم مشاركة أي مواقع بعد", "Henüz paylaşılan konum yok", "Belum ada lokasi yang dibagikan", "Belum ada lokasi dikongsi")
    }
    var locationInstructions: String {
        text("Когда близкий поделится геопозицией, Вы увидите её здесь. Передавать своё местоположение не нужно.",
             "A loved one’s location will appear here when they share it. You don’t need to share yours.",
             "Yaqiningiz joylashuvini ulashsa, u shu yerda ko‘rinadi. O‘z joylashuvingizni ulashishingiz shart emas.",
             "Яқинингиз жойлашувини улашса, у шу ерда кўринади. Ўз жойлашувингизни улашишингиз шарт эмас.",
             "سيظهر موقع قريبك هنا عندما يشاركه معك. لا يلزمك مشاركة موقعك.",
             "Yakınınız konumunu paylaştığında burada görünür. Kendi konumunuzu paylaşmanız gerekmez.",
             "Lokasi orang terdekat muncul di sini saat dibagikan. Anda tidak perlu membagikan lokasi Anda.",
             "Lokasi orang tersayang dipaparkan di sini apabila dikongsi. Anda tidak perlu berkongsi lokasi sendiri.")
    }
    var open: String {
        text("Открыть приглашение", "Open invitation", "Taklifni ochish", "Таклифни очиш", "فتح الدعوة",
             "Daveti aç", "Buka undangan", "Buka jemputan")
    }
    var invitation: String {
        text("Приглашение", "Invitation", "Taklif", "Таклиф", "الدعوة", "Davet", "Undangan", "Jemputan")
    }
    var choose: String {
        text("Откройте ссылку из сообщения близкого, введите код или отсканируйте QR-код приглашения.",
             "Open the link your loved one sent you, enter the invitation code or scan the QR code.",
             "Yaqiningiz yuborgan havolani oching, taklif kodini kiriting yoki QR-kodni skanerlang.",
             "Яқинингиз юборган ҳаволани очинг, таклиф кодини киритинг ёки QR-кодни сканерланг.",
             "افتح الرابط الذي أرسله قريبك أو أدخل رمز الدعوة أو امسح رمز QR.",
             "Yakınınızın gönderdiği bağlantıyı açın, davet kodunu girin veya QR kodunu tarayın.",
             "Buka tautan dari orang terdekat, masukkan kode undangan, atau pindai kode QR.",
             "Buka pautan daripada orang tersayang, masukkan kod jemputan atau imbas kod QR.")
    }
    var enterCode: String {
        text("Ввести код", "Enter code", "Kodni kiritish", "Кодни киритиш", "إدخال الرمز",
             "Kodu gir", "Masukkan kode", "Masukkan kod")
    }
    var code: String {
        text("Код приглашения", "Invitation code", "Taklif kodi", "Таклиф коди", "رمز الدعوة",
             "Davet kodu", "Kode undangan", "Kod jemputan")
    }
    var codeInstructions: String {
        text("Вставьте ссылку или код из приглашения.", "Paste the invitation link or code.",
             "Taklif havolasi yoki kodini joylang.", "Таклиф ҳаволаси ёки кодини жойланг.",
             "ألصق رابط الدعوة أو رمزها.", "Davet bağlantısını veya kodunu yapıştırın.",
             "Tempel tautan atau kode undangan.", "Tampal pautan atau kod jemputan.")
    }
    var scan: String {
        text("Сканировать QR-код", "Scan QR code", "QR-kodni skanerlash", "QR-кодни сканерлаш",
             "مسح رمز QR", "QR kodunu tara", "Pindai kode QR", "Imbas kod QR")
    }
    var skip: String {
        text("Продолжить без приглашения", "Continue without an invitation", "Taklifsiz davom etish", "Таклифсиз давом этиш",
             "المتابعة بدون دعوة", "Davet olmadan devam et", "Lanjutkan tanpa undangan", "Teruskan tanpa jemputan")
    }
    var invalid: String {
        text("Не удалось распознать приглашение iumrah. Проверьте код или ссылку.", "We couldn’t read this iumrah invitation. Check the code or link.",
             "iumrah taklifi aniqlanmadi. Kod yoki havolani tekshiring.", "iumrah таклифи аниқланмади. Код ёки ҳаволани текширинг.",
             "تعذّر التعرّف على دعوة iumrah. تحقّق من الرمز أو الرابط.", "iumrah daveti tanınamadı. Kodu veya bağlantıyı kontrol edin.",
             "Undangan iumrah tidak dikenali. Periksa kode atau tautannya.", "Jemputan iumrah tidak dikenali. Semak kod atau pautan.")
    }
    var adult: String {
        text("Мне исполнилось 18 лет", "I’m 18 or older", "Men 18 yoshga to‘lganman", "Мен 18 ёшга тўлганман",
             "عمري 18 عامًا أو أكثر", "18 yaşında veya daha büyüğüm", "Saya berusia 18 tahun atau lebih", "Saya berumur 18 tahun ke atas")
    }
    var cameraUnavailable: String {
        text("Камера недоступна. Введите код вручную или разрешите доступ к камере в настройках.",
             "Camera unavailable. Enter the code manually or allow camera access in Settings.",
             "Kamera ishlamayapti. Kodni kiriting yoki sozlamalarda kameraga ruxsat bering.",
             "Камера ишламаяпти. Кодни киритинг ёки созламаларда камерага рухсат беринг.",
             "الكاميرا غير متاحة. أدخل الرمز يدوياً أو اسمح بالوصول إلى الكاميرا في الإعدادات.",
             "Kamera kullanılamıyor. Kodu elle girin veya Ayarlar’dan kameraya izin verin.",
             "Kamera tidak tersedia. Masukkan kode secara manual atau izinkan akses kamera di Pengaturan.",
             "Kamera tidak tersedia. Masukkan kod secara manual atau benarkan akses kamera dalam Tetapan.")
    }
}
