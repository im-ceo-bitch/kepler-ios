import Foundation

extension FamilyObserverCopy {
    var careTitle: String {
        text("Написать в поддержку", "Contact support", "Yordam xizmatiga yozish", "Ёрдам хизматига ёзиш",
             "مراسلة الدعم", "Desteğe yazın", "Hubungi dukungan", "Hubungi sokongan")
    }
    var careQuestion: String {
        text("Чем помочь?", "How can we help?", "Qanday yordam kerak?", "Қандай ёрдам керак?",
             "كيف يمكننا مساعدتك؟", "Nasıl yardımcı olabiliriz?", "Ada yang bisa kami bantu?", "Bagaimana kami boleh membantu?")
    }
    var careMessage: String {
        text("Ваш вопрос о поездке", "Your question about the trip", "Safar haqida savolingiz", "Сафар ҳақида саволингиз",
             "سؤالك عن الرحلة", "Seyahatle ilgili sorunuz", "Pertanyaan Anda tentang perjalanan", "Soalan anda tentang perjalanan")
    }
    var carePrivacy: String {
        text("Обращение увидит служба поддержки. Оно не появится в чате паломника. Не отправляйте пароли и документы.",
             "This goes to support and stays out of the pilgrim’s chat. Please leave out passwords and documents.",
             "Xabarni yordam xizmati ko‘radi. U ziyoratchining chatida ko‘rinmaydi. Parol va hujjatlarni yubormang.",
             "Хабарни ёрдам хизмати кўради. У зиёратчининг чатида кўринмайди. Парол ва ҳужжатларни юборманг.",
             "تصل رسالتك إلى الدعم ولن تظهر في محادثة المعتمر. لا ترسل كلمات المرور أو المستندات.",
             "Mesajınız desteğe gider ve umrecinin sohbetinde görünmez. Şifre veya belge göndermeyin.",
             "Pesan diterima oleh tim dukungan dan tidak muncul di obrolan jemaah. Jangan kirim kata sandi atau dokumen.",
             "Mesej ini diterima oleh pasukan sokongan dan tidak muncul dalam sembang jemaah. Jangan hantar kata laluan atau dokumen.")
    }
    var careName: String {
        text("Ваше имя", "Your name", "Ismingiz", "Исмингиз", "اسمك", "Adınız", "Nama Anda", "Nama anda")
    }
    var careContact: String {
        text("Телефон или почта", "Phone or email", "Telefon yoki email", "Телефон ёки почта",
             "الهاتف أو البريد الإلكتروني", "Telefon veya e-posta", "Telepon atau email", "Telefon atau e-mel")
    }
    var careReply: String {
        text("Контакт можно пропустить. Без него поддержка не сможет Вам ответить.",
             "Contact details are optional. Without them support cannot reply.",
             "Aloqa ma’lumoti ixtiyoriy. Usiz yordam xizmati javob bera olmaydi.",
             "Алоқа маълумоти ихтиёрий. Усиз ёрдам хизмати жавоб бера олмайди.",
             "بيانات الاتصال اختيارية. لن يتمكن الدعم من الرد من دونها.",
             "İletişim bilgisi isteğe bağlıdır. Bu bilgi olmadan destek size yanıt veremez.",
             "Kontak bersifat opsional. Tanpa kontak, tim dukungan tidak dapat membalas.",
             "Maklumat hubungan adalah pilihan. Tanpanya, pasukan sokongan tidak boleh membalas.")
    }
    var careInvalidContact: String {
        text("Введите почту или телефон с кодом страны и знаком +.",
             "Enter an email or a phone number starting with + and the country code.",
             "Email yoki + va mamlakat kodi bilan boshlanadigan telefon raqamini kiriting.",
             "Почта ёки + ва мамлакат коди билан бошланадиган телефон рақамини киритинг.",
             "أدخل بريدًا إلكترونيًا أو رقم هاتف يبدأ بعلامة + ورمز البلد.",
             "E-posta veya + ve ülke koduyla başlayan bir telefon numarası girin.",
             "Masukkan email atau nomor telepon yang diawali + dan kode negara.",
             "Masukkan e-mel atau nombor telefon bermula dengan + dan kod negara.")
    }
    var careContext: String {
        text("Что показать поддержке", "Share with support", "Yordam xizmatiga nimalarni ko‘rsatish", "Ёрдам хизматига нималарни кўрсатиш",
             "ما الذي تريد مشاركته مع الدعم؟", "Destekle paylaşılacak bilgiler", "Bagikan dengan dukungan", "Kongsi dengan pasukan sokongan")
    }
    var careContextHint: String {
        text("Поддержка увидит только выбранные сведения, пока действуют текущие разрешения.",
             "Support can view the details you select while your current permissions remain valid.",
             "Yordam xizmati faqat tanlagan ma’lumotlaringizni amaldagi ruxsatlar muddati davomida ko‘radi.",
             "Ёрдам хизмати фақат танлаган маълумотларингизни амалдаги рухсатлар муддати давомида кўради.",
             "يرى الدعم فقط ما تختاره ما دامت أذوناتك الحالية سارية.",
             "Destek yalnızca seçtiğiniz bilgileri, mevcut izinleriniz geçerli olduğu sürece görebilir.",
             "Tim dukungan hanya dapat melihat detail yang Anda pilih selama izin saat ini berlaku.",
             "Pasukan sokongan hanya boleh melihat butiran pilihan anda selagi kebenaran semasa masih sah.")
    }
    var carePilgrim: String {
        text("Имя паломника", "Pilgrim’s name", "Ziyoratchining ismi", "Зиёратчининг исми",
             "اسم المعتمر", "Umrecinin adı", "Nama jemaah", "Nama jemaah")
    }
    var careStatus: String {
        text("Статус поездки", "Trip status", "Safar holati", "Сафар ҳолати",
             "حالة الرحلة", "Seyahat durumu", "Status perjalanan", "Status perjalanan")
    }
    var careDates: String {
        text("Даты поездки", "Trip dates", "Safar sanalari", "Сафар саналари",
             "تواريخ الرحلة", "Seyahat tarihleri", "Tanggal perjalanan", "Tarikh perjalanan")
    }
    var careSend: String {
        text("Отправить", "Send", "Yuborish", "Юбориш", "إرسال", "Gönder", "Kirim", "Hantar")
    }
    var careDone: String {
        text("Поддержка получила обращение", "Support received your request", "Yordam xizmati murojaatingizni oldi", "Ёрдам хизмати мурожаатингизни олди",
             "تلقّى الدعم طلبك", "Destek talebinizi aldı", "Tim dukungan menerima pesan Anda", "Pasukan sokongan menerima mesej anda")
    }
    var careWillReply: String {
        text("Поддержка сможет ответить по указанному контакту.", "Support can reply using the contact details you provided.",
             "Javob olish uchun aloqa ma’lumotingizni qoldirdingiz.", "Жавоб олиш учун алоқа маълумотингизни қолдирдингиз.",
             "لقد تركت بيانات الاتصال للرد عليك.", "Yanıt için iletişim bilgilerinizi bıraktınız.",
             "Anda menyertakan kontak untuk balasan.", "Anda menyertakan maklumat hubungan untuk balasan.")
    }
    var careNoReply: String {
        text("Вы отправили сообщение без контакта для ответа.", "You sent this message without a reply address.",
             "Xabarni aloqa ma’lumotisiz yubordingiz.", "Хабарни алоқа маълумотисиз юбордингиз.",
             "أرسلت الرسالة من دون بيانات للرد.", "Mesajı iletişim bilgisi olmadan gönderdiniz.",
             "Pesan dikirim tanpa kontak untuk balasan.", "Mesej dihantar tanpa maklumat hubungan untuk balasan.")
    }
}
