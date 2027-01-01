extension FamilyAccessError {
    func message(_ language: AppSettingsStore.Language) -> String {
        switch code {
        case "ACCESS_CHANGED", "ACCESS_DENIED":
            return FamilyObserverCopy(language: language).restrictedAccess
        case "INVALID_REQUEST", "INVALID_ACCESS":
            return IumrahNavigationCopy.text(language,
                "Проверьте введённые данные.", "Check the details you entered.",
                "Kiritilgan ma’lumotlarni tekshiring.", "Киритилган маълумотларни текширинг.",
                "تحقق من البيانات المدخلة.", "Girdiğiniz bilgileri kontrol edin.",
                "Periksa data yang Anda masukkan.", "Semak maklumat yang anda masukkan.")
        case "INVALID_CONTACT":
            return IumrahNavigationCopy.text(language,
                "Проверьте почту или номер телефона с кодом страны.", "Check the email or phone number with country code.",
                "Email yoki mamlakat kodi bilan telefon raqamini tekshiring.", "Email ёки мамлакат коди билан телефон рақамини текширинг.",
                "تحقق من البريد الإلكتروني أو رقم الهاتف مع رمز الدولة.", "E-postayı veya ülke koduyla telefon numarasını kontrol edin.",
                "Periksa email atau nomor telepon beserta kode negara.", "Semak e-mel atau nombor telefon berserta kod negara.")
        case "ACCOUNT_REQUIRED":
            return IumrahNavigationCopy.text(language,
                "Для этого действия войдите в аккаунт.", "Sign in to continue.",
                "Davom etish uchun tizimga kiring.", "Давом этиш учун тизимга киринг.",
                "سجّل الدخول للمتابعة.", "Devam etmek için giriş yapın.",
                "Masuk untuk melanjutkan.", "Log masuk untuk meneruskan.")
        case "VERIFIED_CONTACT_REQUIRED":
            return IumrahNavigationCopy.text(language,
                "Войдите по почте или номеру, на который отправлено приглашение.",
                "Sign in with the email or phone number that received the invitation.",
                "Taklif kelgan email yoki telefon raqami orqali kiring.",
                "Таклиф келган email ёки телефон рақами орқали киринг.",
                "سجّل الدخول بالبريد الإلكتروني أو رقم الهاتف الذي تلقى الدعوة.",
                "Davetin gönderildiği e-posta veya telefon numarasıyla giriş yapın.",
                "Masuk dengan email atau nomor telepon yang menerima undangan.",
                "Log masuk dengan e-mel atau nombor telefon yang menerima jemputan.")
        case "OWNER_REQUIRED":
            return IumrahNavigationCopy.text(language,
                "Только владелец поездки может изменить доступ.", "Only the trip owner can change access.",
                "Ruxsatni faqat safar egasi o‘zgartira oladi.", "Рухсатни фақат сафар эгаси ўзгартира олади.",
                "يمكن لصاحب الرحلة فقط تغيير صلاحية الوصول.", "Erişimi yalnızca seyahat sahibi değiştirebilir.",
                "Hanya pemilik perjalanan yang dapat mengubah akses.", "Hanya pemilik perjalanan boleh mengubah akses.")
        case "WRONG_RECIPIENT":
            return IumrahNavigationCopy.text(language,
                "Приглашение адресовано другому человеку.", "This invitation is for someone else.",
                "Taklif boshqa kishiga yuborilgan.", "Таклиф бошқа кишига юборилган.",
                "هذه الدعوة لشخص آخر.", "Bu davet başka bir kişiye ait.",
                "Undangan ini untuk orang lain.", "Jemputan ini untuk orang lain.")
        case "AGE_REQUIRED":
            return IumrahNavigationCopy.text(language,
                "Подтвердите, что Вам исполнилось 18 лет.", "Confirm that you are at least 18.",
                "18 yoshga to‘lganingizni tasdiqlang.", "18 ёшга тўлганингизни тасдиқланг.",
                "أكد أن عمرك 18 عامًا على الأقل.", "En az 18 yaşında olduğunuzu onaylayın.",
                "Pastikan usia Anda minimal 18 tahun.", "Sahkan anda berumur sekurang-kurangnya 18 tahun.")
        case "INVITE_UNAVAILABLE":
            return IumrahNavigationCopy.text(language,
                "Приглашение недоступно. Попросите новое.", "This invitation is unavailable. Ask for a new one.",
                "Taklif mavjud emas. Yangisini so‘rang.", "Таклиф мавжуд эмас. Янгисини сўранг.",
                "الدعوة غير متاحة. اطلب دعوة جديدة.", "Davet kullanılamıyor. Yeni bir davet isteyin.",
                "Undangan tidak tersedia. Minta yang baru.", "Jemputan tidak tersedia. Minta jemputan baharu.")
        case "INVITE_EXPIRED":
            return IumrahNavigationCopy.text(language,
                "Срок приглашения истёк. Попросите новое.", "This invitation has expired. Ask for a new one.",
                "Taklif muddati tugadi. Yangisini so‘rang.", "Таклиф муддати тугади. Янгисини сўранг.",
                "انتهت صلاحية الدعوة. اطلب دعوة جديدة.", "Davetin süresi doldu. Yeni bir davet isteyin.",
                "Undangan kedaluwarsa. Minta yang baru.", "Jemputan telah tamat tempoh. Minta jemputan baharu.")
        case "INVITE_USED":
            return IumrahNavigationCopy.text(language,
                "Этим приглашением уже воспользовались.", "This invitation has already been used.",
                "Bu taklifdan allaqachon foydalanilgan.", "Бу таклифдан аллақачон фойдаланилган.",
                "استُخدمت هذه الدعوة من قبل.", "Bu davet zaten kullanıldı.",
                "Undangan ini sudah digunakan.", "Jemputan ini sudah digunakan.")
        case "TRIP_UNAVAILABLE":
            return IumrahNavigationCopy.text(language,
                "Эта поездка больше недоступна.", "This trip is no longer available.",
                "Bu safar endi mavjud emas.", "Бу сафар энди мавжуд эмас.",
                "لم تعد هذه الرحلة متاحة.", "Bu seyahat artık kullanılamıyor.",
                "Perjalanan ini sudah tidak tersedia.", "Perjalanan ini tidak lagi tersedia.")
        case "WRONG_CODE":
            return IumrahNavigationCopy.text(language,
                "Код не совпадает. Сверьте шесть цифр с близким.", "The code doesn’t match. Check all six digits with your loved one.",
                "Kod mos kelmadi. Yaqiningiz bilan olti raqamni tekshiring.", "Код мос келмади. Яқинингиз билан олти рақамни текширинг.",
                "الرمز غير مطابق. راجع الأرقام الستة مع قريبك.", "Kod eşleşmiyor. Altı rakamı yakınınızla kontrol edin.",
                "Kode tidak cocok. Periksa keenam digit bersama kerabat Anda.", "Kod tidak sepadan. Semak keenam-enam digit dengan ahli keluarga.")
        case "RATE_LIMITED":
            return IumrahNavigationCopy.text(language,
                "Слишком много попыток. Повторите чуть позже.", "Too many attempts. Try again shortly.",
                "Urinishlar juda ko‘p. Birozdan keyin qayta urining.", "Уринишлар жуда кўп. Бироздан кейин қайта урининг.",
                "محاولات كثيرة. أعد المحاولة بعد قليل.", "Çok fazla deneme. Biraz sonra tekrar deneyin.",
                "Terlalu banyak percobaan. Coba lagi nanti.", "Terlalu banyak percubaan. Cuba sebentar lagi.")
        case "SESSION_INVALID":
            return IumrahNavigationCopy.text(language,
                "Срок доступа истёк. Откройте новое приглашение.", "Access has expired. Open a new invitation.",
                "Ruxsat muddati tugadi. Yangi taklifni oching.", "Рухсат муддати тугади. Янги таклифни очинг.",
                "انتهت صلاحية الوصول. افتح دعوة جديدة.", "Erişim süresi doldu. Yeni bir davet açın.",
                "Akses kedaluwarsa. Buka undangan baru.", "Akses telah tamat tempoh. Buka jemputan baharu.")
        case "SESSION_CONFLICT":
            return IumrahNavigationCopy.text(language,
                "Это приглашение уже принято в другом аккаунте.", "Another account has accepted this invitation.",
                "Bu taklif boshqa akkauntda qabul qilingan.", "Бу таклиф бошқа аккаунтда қабул қилинган.",
                "تم قبول هذه الدعوة في حساب آخر.", "Bu davet başka bir hesapta kabul edildi.",
                "Undangan sudah diterima di akun lain.", "Jemputan telah diterima dalam akaun lain.")
        case "OFFLINE":
            return IumrahNavigationCopy.text(language,
                "Нет связи. Проверьте подключение и повторите попытку.", "Check your internet connection and try again.",
                "Internet aloqasini tekshirib, qayta urining.", "Интернет алоқасини текшириб, қайта урининг.",
                "تحقق من اتصالك بالإنترنت وأعد المحاولة.", "İnternet bağlantınızı kontrol edip tekrar deneyin.",
                "Periksa koneksi internet dan coba lagi.", "Semak sambungan internet dan cuba lagi.")
        default:
            return IumrahNavigationCopy.text(language,
                "Сейчас не удаётся обновить данные. Повторите позже.", "Couldn’t update right now. Try again later.",
                "Hozir yangilab bo‘lmadi. Keyinroq qayta urining.", "Ҳозир янгилаб бўлмади. Кейинроқ қайта урининг.",
                "تعذّر التحديث الآن. أعد المحاولة لاحقًا.", "Şu anda güncellenemiyor. Daha sonra tekrar deneyin.",
                "Belum dapat memperbarui data. Coba lagi nanti.", "Tidak dapat mengemas kini sekarang. Cuba lagi nanti.")
        }
    }
}
