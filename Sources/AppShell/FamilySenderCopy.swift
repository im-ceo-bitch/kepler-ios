import Foundation

struct FamilySenderCopy {
    let language: AppSettingsStore.Language

    private func text(_ ru: String, _ en: String, _ uz: String, _ cy: String,
                      _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var invitation: String { FamilyObserverCopy(language: language).invitation }
    var adult: String { FamilyObserverCopy(language: language).adult }
    var unavailable: String {
        text("Приглашение недоступно. Обновите список.", "Invitation unavailable. Refresh the list.",
             "Taklif mavjud emas. Ro‘yxatni yangilang.", "Таклиф мавжуд эмас. Рўйхатни янгиланг.",
             "الدعوة غير متاحة. حدّث القائمة.", "Davet kullanılamıyor. Listeyi yenileyin.",
             "Undangan tidak tersedia. Muat ulang daftar.", "Jemputan tidak tersedia. Muat semula senarai.")
    }

    var title: String {
        text("Поделиться поездкой", "Share a trip", "Safarni ulashish", "Сафарни улашиш",
             "مشاركة الرحلة", "Seyahati paylaş", "Bagikan perjalanan", "Kongsi perjalanan")
    }
    var signIn: String {
        text("Войдите, чтобы поделиться своей поездкой.", "Sign in to share your trip.",
             "Safaringizni ulashish uchun kiring.", "Сафарингизни улашиш учун киринг.",
             "سجّل الدخول لمشاركة رحلتك.", "Seyahatinizi paylaşmak için giriş yapın.",
             "Masuk untuk membagikan perjalanan Anda.", "Log masuk untuk berkongsi perjalanan anda.")
    }
    var preview: String {
        text("Для отправки приглашения выйдите из режима просмотра.", "Leave preview to send an invitation.",
             "Taklif yuborish uchun namoyishdan chiqing.", "Таклиф юбориш учун намойишдан чиқинг.",
             "اخرج من المعاينة لإرسال دعوة.", "Davet göndermek için önizlemeden çıkın.",
             "Keluar dari pratinjau untuk mengirim undangan.", "Keluar daripada pratonton untuk menghantar jemputan.")
    }
    var noTrips: String {
        text("Поделиться поездкой можно после оплаты или подтверждения бронирования и до окончания поездки.",
             "You can share a trip after payment or booking confirmation and until the trip ends.",
             "To‘lov yoki bron tasdig‘idan so‘ng safar tugaguncha uni ulashishingiz mumkin.",
             "Тўлов ёки брон тасдиғидан сўнг сафар тугагунча уни улашишингиз мумкин.",
             "يمكنك مشاركة الرحلة بعد الدفع أو تأكيد الحجز وحتى نهاية الرحلة.",
             "Ödeme veya rezervasyon onayından sonra seyahatiniz bitene kadar paylaşabilirsiniz.",
             "Perjalanan bisa dibagikan setelah pembayaran atau konfirmasi pemesanan hingga perjalanan selesai.",
             "Anda boleh berkongsi perjalanan selepas bayaran atau pengesahan tempahan sehingga perjalanan tamat.")
    }
    var tripError: String {
        text("Не удалось загрузить поездки. Попробуйте ещё раз.", "Couldn’t load trips. Please try again.",
             "Safarlar yuklanmadi. Qayta urining.", "Сафарлар юкланмади. Қайта урининг.",
             "تعذّر تحميل الرحلات. حاول مجددًا.", "Seyahatler yüklenemedi. Tekrar deneyin.",
             "Gagal memuat perjalanan. Coba lagi.", "Gagal memuatkan perjalanan. Cuba lagi.")
    }
    var invite: String {
        text("Пригласить близкого", "Invite a loved one", "Yaqinimni taklif qilish", "Яқинимни таклиф қилиш",
             "دعوة شخص مقرّب", "Yakınını davet et", "Undang orang terdekat", "Jemput orang tersayang")
    }
    var list: String {
        text("Мои приглашения", "My invitations", "Takliflarim", "Таклифларим",
             "دعواتي", "Davetlerim", "Undangan saya", "Jemputan saya")
    }
    var refresh: String {
        text("Обновить", "Refresh", "Yangilash", "Янгилаш", "تحديث", "Yenile", "Muat ulang", "Muat semula")
    }
    var trip: String {
        text("Поездка", "Trip", "Safar", "Сафар", "الرحلة", "Seyahat", "Perjalanan", "Perjalanan")
    }
    var recipientTitle: String {
        text("Кому отправить", "Recipient", "Kimga yuboriladi", "Кимга юборилади",
             "المستلم", "Alıcı", "Penerima", "Penerima")
    }
    var link: String {
        text("Ссылка", "Link", "Havola", "Ҳавола", "رابط", "Bağlantı", "Tautan", "Pautan")
    }
    var email: String {
        text("Почта", "Email", "Email", "Email", "البريد", "E-posta", "Email", "E-mel")
    }
    var phone: String {
        text("Телефон", "Phone", "Telefon", "Телефон", "الهاتف", "Telefon", "Telepon", "Telefon")
    }
    var openHint: String {
        text("Отправьте ссылку или код либо покажите QR-код. В течение 24 часов сверьте код с близким и подтвердите доступ.",
             "Send a link or code, or show the QR code. Verify the code with your loved one and approve access within 24 hours.",
             "Havola yoki kodni yuboring yoxud QR-kodni ko‘rsating. 24 soat ichida kodni yaqiningiz bilan solishtirib, ruxsat bering.",
             "Ҳавола ёки кодни юборинг ёхуд QR-кодни кўрсатинг. 24 соат ичида кодни яқинингиз билан солиштириб, рухсат беринг.",
             "أرسل رابطًا أو رمزًا أو اعرض رمز QR. تحقّق من الرمز مع قريبك ووافق على الوصول خلال 24 ساعة.",
             "Bağlantıyı veya kodu gönderin ya da QR kodunu gösterin. 24 saat içinde yakınınızla kodu doğrulayıp erişimi onaylayın.",
             "Kirim tautan atau kode, atau tampilkan kode QR. Cocokkan kode dengan orang terdekat dan setujui akses dalam 24 jam.",
             "Hantar pautan atau kod, atau tunjukkan kod QR. Semak kod dengan orang tersayang dan luluskan akses dalam 24 jam.")
    }
    var addressedHint: String {
        text("Укажите подтверждённый контакт близкого в iumrah. Ссылку нужно отправить самостоятельно. Только этот человек может принять её в течение 24 часов.",
             "Use a contact verified in iumrah. Share the link yourself. Only this person can accept it within 24 hours.",
             "iumrah’da tasdiqlangan kontaktni kiriting. Havolani o‘zingiz yuboring. Uni 24 soat ichida faqat shu kishi qabul qila oladi.",
             "iumrah’да тасдиқланган контактни киритинг. Ҳаволани ўзингиз юборинг. Уни 24 соат ичида фақат шу киши қабул қила олади.",
             "أدخل وسيلة اتصال موثّقة في iumrah. أرسل الرابط بنفسك. لا يمكن قبول الدعوة خلال 24 ساعة إلا من هذا الشخص.",
             "iumrah üzerinden doğrulanmış iletişim bilgisini kullanın. Bağlantıyı siz gönderin. 24 saat içinde yalnızca bu kişi kabul edebilir.",
             "Gunakan kontak yang terverifikasi di iumrah. Kirim sendiri tautannya. Hanya orang ini yang bisa menerimanya dalam 24 jam.",
             "Gunakan maklumat hubungan yang disahkan dalam iumrah. Hantar sendiri pautan itu. Hanya orang ini boleh menerimanya dalam 24 jam.")
    }
    var create: String {
        text("Создать приглашение", "Create invitation", "Taklif yaratish", "Таклиф яратиш",
             "إنشاء دعوة", "Davet oluştur", "Buat undangan", "Cipta jemputan")
    }
    var replace: String {
        text("Создать новую ссылку", "Create a new link", "Yangi havola yaratish", "Янги ҳавола яратиш",
             "إنشاء رابط جديد", "Yeni bağlantı oluştur", "Buat tautan baru", "Cipta pautan baharu")
    }
    var replacing: String {
        text("Прежнее приглашение перестанет действовать.", "The previous invitation will stop working.",
             "Avvalgi taklif bekor bo‘ladi.", "Аввалги таклиф бекор бўлади.",
             "ستنتهي صلاحية الدعوة السابقة.", "Eski davet geçersiz olur.",
             "Undangan sebelumnya tidak akan berlaku lagi.", "Jemputan terdahulu tidak lagi sah.")
    }
    var share: String {
        text("Отправить ссылку", "Share link", "Havolani yuborish", "Ҳаволани юбориш",
             "إرسال الرابط", "Bağlantıyı gönder", "Kirim tautan", "Hantar pautan")
    }
    var shareHint: String {
        text("Покажите QR-код близкому или отправьте приглашение лично.", "Show your loved one this QR code or send the invitation privately.",
             "Yaqiningizga QR-kodni ko‘rsating yoki taklifni shaxsan yuboring.", "Яқинингизга QR-кодни кўрсатинг ёки таклифни шахсан юборинг.",
             "اعرض رمز QR لقريبك أو أرسل الدعوة على انفراد.", "Yakınınıza QR kodunu gösterin veya daveti özel olarak gönderin.",
             "Tunjukkan kode QR kepada orang terdekat atau kirim undangan secara pribadi.", "Tunjukkan kod QR kepada orang tersayang atau hantar jemputan secara peribadi.")
    }
    var qr: String {
        text("QR-код приглашения", "Invitation QR code", "Taklif QR-kodi", "Таклиф QR-коди",
             "رمز QR للدعوة", "Davet QR kodu", "Kode QR undangan", "Kod QR jemputan")
    }
    var copyCode: String {
        text("Скопировать код", "Copy code", "Kodni nusxalash", "Кодни нусхалаш",
             "نسخ الرمز", "Kodu kopyala", "Salin kode", "Salin kod")
    }
    var copied: String {
        text("Код скопирован", "Code copied", "Kod nusxalandi", "Код нусхаланди",
             "تم نسخ الرمز", "Kod kopyalandı", "Kode disalin", "Kod disalin")
    }
    var privateLink: String {
        text("Приглашение ещё действует. Чтобы отправить его повторно, создайте новую ссылку.",
             "This invitation is still valid. Create a new link to send it again.",
             "Taklif hali ham amal qiladi. Qayta yuborish uchun yangi havola yarating.",
             "Таклиф ҳали ҳам амал қилади. Қайта юбориш учун янги ҳавола яратинг.",
             "الدعوة ما زالت صالحة. أنشئ رابطًا جديدًا لإعادة إرسالها.", "Davet hâlâ geçerli. Tekrar göndermek için yeni bağlantı oluşturun.",
             "Undangan masih berlaku. Buat tautan baru untuk mengirimnya lagi.", "Jemputan masih sah. Cipta pautan baharu untuk menghantarnya semula.")
    }
    var verifyHint: String {
        text("Позвоните близкому по знакомому номеру и попросите назвать шесть цифр на его экране. Если ответил другой человек, отмените приглашение.",
             "Call your loved one on a number you know and ask for the six digits on their screen. Cancel if it’s someone else.",
             "Yaqiningizga tanish raqam orqali qo‘ng‘iroq qilib, ekrandagi olti raqamni so‘rang. Boshqa odam javob bersa, taklifni bekor qiling.",
             "Яқинингизга таниш рақам орқали қўнғироқ қилиб, экрандаги олти рақамни сўранг. Бошқа одам жавоб берса, таклифни бекор қилинг.",
             "اتصل بقريبك على رقم تعرفه واطلب الأرقام الستة على شاشته. ألغِ الدعوة إن كان شخصًا آخر.",
             "Yakınınızı bildiğiniz bir numaradan arayın ve ekrandaki altı rakamı sorun. Başka biriyse daveti iptal edin.",
             "Telepon orang terdekat di nomor yang Anda kenal dan minta enam digit di layarnya. Batalkan jika orangnya berbeda.",
             "Hubungi orang tersayang di nombor yang anda kenali dan minta enam digit pada skrin mereka. Batalkan jika orangnya berbeza.")
    }
    var code: String {
        text("Код из 6 цифр", "6-digit code", "6 xonali kod", "6 хонали код",
             "رمز من 6 أرقام", "6 haneli kod", "Kode 6 digit", "Kod 6 digit")
    }
    var match: String {
        text("Коды совпадают", "Codes match", "Kodlar mos", "Кодлар мос",
             "الرمزان متطابقان", "Kodlar eşleşiyor", "Kode sesuai", "Kod sepadan")
    }
    var confirm: String {
        text("Подтвердить доступ", "Approve access", "Ruxsat berish", "Рухсат бериш",
             "تأكيد الوصول", "Erişimi onayla", "Setujui akses", "Luluskan akses")
    }
    var cancel: String {
        text("Отменить приглашение", "Cancel invitation", "Taklifni bekor qilish", "Таклифни бекор қилиш",
             "إلغاء الدعوة", "Daveti iptal et", "Batalkan undangan", "Batalkan jemputan")
    }
    var revoke: String {
        text("Закрыть доступ", "Revoke access", "Ruxsatni bekor qilish", "Рухсатни бекор қилиш",
             "إلغاء الوصول", "Erişimi kaldır", "Cabut akses", "Tarik balik akses")
    }
    var revokeMessage: String {
        text("По этому приглашению больше нельзя будет увидеть поездку.", "This invitation will no longer give access to your trip.",
             "Bu taklif orqali safarni ko‘rib bo‘lmaydi.", "Бу таклиф орқали сафарни кўриб бўлмайди.",
             "لن يعود بالإمكان عرض الرحلة عبر هذه الدعوة.", "Bu davetle artık seyahatiniz görülemez.",
             "Perjalanan tidak lagi bisa dilihat melalui undangan ini.", "Perjalanan tidak lagi boleh dilihat melalui jemputan ini.")
    }

    func symbol(_ state: String) -> String {
        switch state {
        case "pending": return "person.badge.clock"
        case "issued": return "envelope"
        case "active", "completed": return "checkmark.circle"
        case "expired": return "clock"
        default: return "xmark.circle"
        }
    }

    func status(_ state: String) -> String {
        switch state {
        case "issued":
            return text("Ожидаем принятия", "Waiting for acceptance", "Qabul qilinishi kutilmoqda", "Қабул қилиниши кутилмоқда",
                        "بانتظار القبول", "Kabul bekleniyor", "Menunggu penerimaan", "Menunggu penerimaan")
        case "pending":
            return text("Подтвердите получателя", "Verify the recipient", "Oluvchini tasdiqlang", "Олувчини тасдиқланг",
                        "تحقّق من المستلم", "Alıcıyı doğrulayın", "Verifikasi penerima", "Sahkan penerima")
        case "active":
            return text("Доступ открыт", "Access granted", "Ruxsat berildi", "Рухсат берилди",
                        "تم منح الوصول", "Erişim verildi", "Akses diberikan", "Akses diberikan")
        case "completed": return FamilySharingCopy(language: language).finished
        case "declined":
            return text("Приглашение отклонено", "Invitation declined", "Taklif rad etildi", "Таклиф рад этилди",
                        "رُفضت الدعوة", "Davet reddedildi", "Undangan ditolak", "Jemputan ditolak")
        case "expired":
            return text("Срок истёк", "Expired", "Muddati tugadi", "Муддати тугади",
                        "انتهت الصلاحية", "Süresi doldu", "Kedaluwarsa", "Tamat tempoh")
        default:
            return text("Доступ закрыт", "Access closed", "Ruxsat bekor qilindi", "Рухсат бекор қилинди",
                        "تم إلغاء الوصول", "Erişim kapatıldı", "Akses ditutup", "Akses ditutup")
        }
    }

    func recipient(_ item: FamilyAccessItem) -> String {
        if let contact = item.maskedContact, !contact.isEmpty { return contact }
        return item.addressed
            ? text("Личное приглашение", "Personal invitation", "Shaxsiy taklif", "Шахсий таклиф",
                   "دعوة شخصية", "Kişisel davet", "Undangan pribadi", "Jemputan peribadi")
            : text("По ссылке или коду", "By link or code", "Havola yoki kod orqali", "Ҳавола ёки код орқали",
                   "عبر رابط أو رمز", "Bağlantı veya kod ile", "Lewat tautan atau kode", "Melalui pautan atau kod")
    }

    func deadlineLabel(_ ms: Double) -> String {
        let style = Date.FormatStyle.dateTime.day().month().hour().minute().locale(Locale(identifier: language.localeIdentifier))
        return Date(timeIntervalSince1970: ms / 1000).formatted(style)
    }

    func time(_ item: FamilyAccessItem) -> String? {
        if item.state == "active", let end = item.validUntil {
            return FamilySharingCopy(language: language).validUntil + " " + deadlineLabel(end)
        }
        guard item.state == "issued" || item.state == "pending", let deadline = item.deadline, deadline > Date.now else { return nil }
        let label = text("Принять до", "Accept by", "Qabul qilish muddati", "Қабул қилиш муддати",
                         "آخر موعد للقبول", "Son kabul tarihi", "Terima sebelum", "Terima sebelum")
        return label + " " + deadlineLabel(deadline.timeIntervalSince1970 * 1000)
    }
}
