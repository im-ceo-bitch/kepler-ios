import Foundation

struct CareCopy {
    let language: AppSettingsStore.Language
    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String, _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    func label(_ target: CareTarget) -> String {
        switch target {
        case .phone: return t("Позвонить", "Call", "Qo‘ng‘iroq", "Қўнғироқ", "اتصال", "Ara", "Telepon", "Panggil")
        case .telegram: return "Telegram"
        case .chat: return t("Чат", "Chat", "Chat", "Чат", "المحادثة", "Sohbet", "Obrolan", "Sembang")
        case .consultant: return t("Консультант", "Consultant", "Maslahatchi", "Маслаҳатчи", "المستشار", "Danışman", "Konsultan", "Perunding")
        case .guide: return t("Гид", "Guide", "Gid", "Гид", "المرشد", "Rehber", "Pemandu", "Pembimbing")
        case .driver: return t("Водитель", "Driver", "Haydovchi", "Ҳайдовчи", "السائق", "Sürücü", "Pengemudi", "Pemandu")
        case .agency: return t("Агентство", "Agency", "Agentlik", "Агентлик", "الوكالة", "Acente", "Agen", "Agensi")
        case .emergency: return t("Срочная помощь", "Emergency", "Shoshilinch yordam", "Шошилинч ёрдам", "الطوارئ", "Acil yardım", "Darurat", "Kecemasan")
        case .help: return t("Центр помощи", "Help center", "Yordam markazi", "Ёрдам маркази", "مركز المساعدة", "Yardım merkezi", "Pusat bantuan", "Pusat bantuan")
        }
    }

    func service(_ item: SaudiCareService) -> String {
        switch item {
        case .unified: return t("Единая служба", "Unified emergency service", "Yagona xizmat", "Ягона хизмат", "الطوارئ الموحدة", "Ortak acil çağrı", "Layanan darurat terpadu", "Kecemasan bersepadu")
        case .ambulance: return t("Скорая помощь", "Ambulance", "Tez yordam", "Тез ёрдам", "الإسعاف", "Ambulans", "Ambulans", "Ambulans")
        case .police: return t("Полиция", "Police", "Politsiya", "Полиция", "الشرطة", "Polis", "Polisi", "Polis")
        case .civilDefense: return t("Пожарные и спасатели", "Fire and rescue", "Yong‘in va qutqaruv", "Ёнғин ва қутқарув", "الدفاع المدني", "İtfaiye ve kurtarma", "Pemadam dan penyelamat", "Bomba dan penyelamat")
        case .traffic: return t("ДТП", "Traffic accidents", "Yo‘l hodisalari", "Йўл ҳодисалари", "الحوادث المرورية", "Trafik kazaları", "Kecelakaan lalu lintas", "Kemalangan jalan raya")
        }
    }

    var country: String { t("Только в Саудовской Аравии", "In Saudi Arabia only", "Faqat Saudiya Arabistonida", "Фақат Саудия Арабистонида", "داخل السعودية فقط", "Yalnızca Suudi Arabistan’da", "Hanya di Arab Saudi", "Di Arab Saudi sahaja") }
    var regions: String {
        t("Регионы Мекки, Медины, Эр-Рияда и Восточная провинция", "Makkah, Madinah, Riyadh and Eastern Province",
          "Makka, Madina, Riyod va Sharqiy viloyat", "Макка, Мадина, Риёд ва Шарқий вилоят",
          "مناطق مكة المكرمة والمدينة المنورة والرياض والمنطقة الشرقية", "Mekke, Medine, Riyad ve Doğu Bölgesi",
          "Wilayah Makkah, Madinah, Riyadh dan Provinsi Timur", "Wilayah Makkah, Madinah, Riyadh dan Wilayah Timur")
    }
    var unavailable: String { t("Не удалось открыть", "Could not open", "Ochib bo‘lmadi", "Очиб бўлмади", "تعذّر الفتح", "Açılamadı", "Tidak dapat membuka", "Tidak dapat membuka") }
    var openChat: String { t("Открыть чат Care", "Open Care chat", "Care chatini ochish", "Care чатини очиш", "فتح محادثة Care", "Care sohbetini aç", "Buka obrolan Care", "Buka sembang Care") }
    var careDescription: String {
        t("Помощь до, во время и после поездки", "Help before, during and after your trip",
          "Safardan oldin, davomida va keyin yordam", "Сафардан олдин, давомида ва кейин ёрдам",
          "الدعم قبل الرحلة وأثناءها وبعدها", "Seyahat öncesi, sırası ve sonrasında destek",
          "Bantuan sebelum, selama dan setelah perjalanan", "Bantuan sebelum, semasa dan selepas perjalanan")
    }
    var request: String { t("Оставить заявку", "Request help", "So‘rov qoldirish", "Сўров қолдириш", "طلب المساعدة", "Talep gönder", "Minta bantuan", "Mohon bantuan") }
    var ask: String { t("Уточнить в iumrah Care", "Ask iumrah Care", "iumrah Care’dan so‘rash", "iumrah Care’дан сўраш", "اسأل iumrah Care", "iumrah Care’e sor", "Tanya iumrah Care", "Tanya iumrah Care") }
    var team: String { t("Ваша команда", "Your team", "Jamoangiz", "Жамоангиз", "فريقك", "Ekibiniz", "Tim Anda", "Pasukan anda") }

    func role(_ target: CareTarget) -> String {
        switch target {
        case .guide: return t("Ваш гид", "Your guide", "Gidingiz", "Гидингиз", "مرشدك", "Rehberiniz", "Pemandu Anda", "Pembimbing anda")
        case .driver: return t("Ваш водитель", "Your driver", "Haydovchingiz", "Ҳайдовчингиз", "سائقك", "Sürücünüz", "Pengemudi Anda", "Pemandu anda")
        case .agency: return t("Ваше агентство", "Your agency", "Agentligingiz", "Агентлигингиз", "وكالتك", "Acenteniz", "Agen Anda", "Agensi anda")
        default: return label(target)
        }
    }

    func purpose(_ target: CareTarget) -> String {
        switch target {
        case .guide: return t("Сопровождение и место встречи", "Guidance and meeting point", "Hamrohlik va uchrashuv joyi", "Ҳамроҳлик ва учрашув жойи", "المرافقة ونقطة اللقاء", "Rehberlik ve buluşma yeri", "Pendampingan dan titik temu", "Bimbingan dan tempat pertemuan")
        case .driver: return t("Встреча и трансфер", "Pickup and transfer", "Kutib olish va transfer", "Кутиб олиш ва трансфер", "الاستقبال والنقل", "Karşılama ve transfer", "Penjemputan dan transfer", "Jemputan dan pemindahan")
        case .agency: return t("Контакты организатора поездки", "Trip organizer’s contact details", "Safar tashkilotchisi bilan aloqa", "Сафар ташкилотчиси билан алоқа", "بيانات منظّم الرحلة", "Seyahat düzenleyicisinin iletişim bilgileri", "Kontak penyelenggara perjalanan", "Hubungi penganjur perjalanan")
        default: return label(target)
        }
    }

    func inquiry(_ target: CareTarget) -> String {
        switch target {
        case .guide: return t("Подскажите, кто мой гид и как с ним связаться?", "Who is my guide and how can I contact them?", "Gidim kim, u bilan qanday bog‘lanaman?", "Гидим ким, у билан қандай боғланаман?", "من مرشدي وكيف أتواصل معه؟", "Rehberim kim, nasıl ulaşabilirim?", "Siapa pemandu saya dan bagaimana cara menghubunginya?", "Siapa pembimbing saya dan bagaimana untuk menghubunginya?")
        case .driver: return t("Где меня встретит водитель и как с ним связаться?", "Where will my driver meet me and how can I contact them?", "Haydovchi meni qayerda kutib oladi va u bilan qanday bog‘lanaman?", "Ҳайдовчи мени қаерда кутиб олади ва у билан қандай боғланаман?", "أين سيقابلني السائق وكيف أتواصل معه؟", "Sürücü beni nerede karşılayacak ve kendisine nasıl ulaşırım?", "Di mana saya dijemput dan bagaimana menghubungi pengemudi?", "Di manakah saya akan dijemput dan bagaimana untuk menghubungi pemandu?")
        case .agency: return t("Кто организует мою поездку и как связаться с организатором?", "Who is organizing my trip and how can I contact them?", "Safarim tashkilotchisi kim va u bilan qanday bog‘lanaman?", "Сафарим ташкилотчиси ким ва у билан қандай боғланаман?", "من ينظّم رحلتي وكيف أتواصل معه؟", "Seyahatimi kim düzenliyor, nasıl ulaşabilirim?", "Siapa penyelenggara perjalanan saya dan bagaimana cara menghubunginya?", "Siapa penganjur perjalanan saya dan bagaimana untuk menghubunginya?")
        default: return ""
        }
    }
}

extension CareCopy {
    var message: String { t("Написать", "Message", "Yozish", "Ёзиш", "مراسلة", "Mesaj", "Kirim pesan", "Mesej") }
    var callCare: String { t("Позвонить в iumrah Care", "Call iumrah Care", "iumrah Care’ga qo‘ng‘iroq", "iumrah Care’га қўнғироқ", "اتصل بـ iumrah Care", "iumrah Care’i ara", "Hubungi iumrah Care", "Hubungi iumrah Care") }
    var reload: String { t("Обновить контакты", "Refresh contacts", "Kontaktlarni yangilash", "Контактларни янгилаш", "تحديث جهات الاتصال", "İletişim bilgilerini yenile", "Perbarui kontak", "Muat semula kenalan") }
}

extension CareCopy {
    var bookingQuestion: String {
        t("Как найти бронирование?", "How do I find my booking?", "Bronni qanday topaman?", "Бронни қандай топаман?",
          "كيف أجد حجزي؟", "Rezervasyonumu nasıl bulurum?", "Bagaimana menemukan pesanan saya?", "Bagaimana saya boleh mencari tempahan?")
    }
    var bookingAnswer: String {
        t("Откройте «Поездки» и выберите «Найти бронь». Используйте контакт, который указали при бронировании.",
          "Open Trips and choose Find booking. Use the contact details you entered when booking.",
          "Safarlar bo‘limida «Bronni topish»ni tanlang. Bron paytida ko‘rsatgan kontaktingizni kiriting.",
          "Сафарлар бўлимида «Бронни топиш»ни танланг. Брон пайтида кўрсатган контактингизни киритинг.",
          "افتح الرحلات واختر البحث عن حجز. استخدم بيانات الاتصال التي أدخلتها عند الحجز.",
          "Seyahatler bölümünde Rezervasyon bul seçeneğini açıp rezervasyonda kullandığınız iletişim bilgilerini girin.",
          "Buka Perjalanan dan pilih Cari pesanan. Gunakan kontak yang dipakai saat memesan.",
          "Buka Perjalanan dan pilih Cari tempahan. Gunakan butiran hubungan yang diberikan semasa menempah.")
    }
    var documentQuestion: String {
        t("Где мои документы?", "Where are my documents?", "Hujjatlarim qayerda?", "Ҳужжатларим қаерда?",
          "أين مستنداتي؟", "Belgelerim nerede?", "Di mana dokumen saya?", "Di manakah dokumen saya?")
    }
    var documentAnswer: String {
        t("В документах поездки появятся выданные билеты и ваучеры. Если чего-то не хватает, сообщите в чат Care номер бронирования и название документа.",
          "Tickets and vouchers appear once issued. If something is missing, send Care the booking number and document name.",
          "Chiptalar va vaucherlar tayyor bo‘lganda ko‘rinadi. Hujjat yetishmasa, Care chatiga bron raqami va hujjat nomini yozing.",
          "Чипталар ва ваучерлар тайёр бўлганда кўринади. Ҳужжат етишмаса, Care чатига брон рақами ва ҳужжат номини ёзинг.",
          "ستظهر التذاكر والقسائم عند إصدارها. إذا كان هناك مستند مفقود، أرسل رقم الحجز واسم المستند إلى Care.",
          "Bilet ve kuponlar düzenlenince görünür. Eksik bir belge varsa Care’e rezervasyon numaranızı ve belgenin adını yazın.",
          "Tiket dan voucher muncul setelah diterbitkan. Jika ada yang kurang, kirim nomor pesanan dan nama dokumen ke Care.",
          "Tiket dan baucar dipaparkan setelah dikeluarkan. Jika ada yang kurang, hantar nombor tempahan dan nama dokumen kepada Care.")
    }
    var flightQuestion: String {
        t("Что делать, если рейс задержали?", "What if my flight is delayed?", "Reys kechiksa nima qilaman?", "Рейс кечикса нима қиламан?",
          "ماذا أفعل إذا تأخرت رحلتي؟", "Uçuşum gecikirse ne yapmalıyım?", "Bagaimana jika penerbangan terlambat?", "Bagaimana jika penerbangan lewat?")
    }
    var flightAnswer: String {
        t("Уточните время прилёта у авиакомпании. Напишите в чат Care номер рейса и новое время, чтобы согласовать встречу и трансфер.",
          "Confirm the new arrival time with your airline. Send the flight number and updated time to Care to coordinate pickup.",
          "Yangi kelish vaqtini aviakompaniyadan bilib oling. Kutib olishni kelishish uchun reys raqami va yangi vaqtni Care’ga yuboring.",
          "Янги келиш вақтини авиакомпаниядан билиб олинг. Кутиб олишни келишиш учун рейс рақами ва янги вақтни Care’га юборинг.",
          "تأكد من وقت الوصول الجديد مع شركة الطيران. أرسل رقم الرحلة والوقت الجديد إلى Care لتنسيق الاستقبال.",
          "Yeni varış saatini hava yolundan doğrulayın. Karşılama için uçuş numarasını ve yeni saati Care’e gönderin.",
          "Konfirmasi waktu kedatangan baru dengan maskapai. Kirim nomor penerbangan dan waktu baru ke Care untuk mengatur penjemputan.",
          "Sahkan waktu ketibaan baharu dengan syarikat penerbangan. Hantar nombor penerbangan dan waktu baharu kepada Care untuk mengatur jemputan.")
    }
    var changesQuestion: String {
        t("Как изменить поездку?", "How can I change my trip?", "Safarni qanday o‘zgartiraman?", "Сафарни қандай ўзгартираман?",
          "كيف أعدّل رحلتي؟", "Seyahatimi nasıl değiştiririm?", "Bagaimana mengubah perjalanan?", "Bagaimana saya boleh mengubah perjalanan?")
    }
    var changesAnswer: String {
        t("Укажите номер бронирования и что хотите изменить. Перед подтверждением уточните у поддержки доступность и разницу в цене.",
          "Tell support your booking number and what you want to change. Check availability and any price difference before confirming.",
          "Bron raqami va kerakli o‘zgarishni yozing. Tasdiqlashdan oldin mavjudlik va narx farqini so‘rang.",
          "Брон рақами ва керакли ўзгаришни ёзинг. Тасдиқлашдан олдин мавжудлик ва нарх фарқини сўранг.",
          "أرسل رقم الحجز والتغيير المطلوب للدعم. استفسر عن التوفر وفارق السعر قبل التأكيد.",
          "Rezervasyon numaranızı ve değişiklik talebinizi desteğe iletin. Onaylamadan önce uygunluğu ve fiyat farkını sorun.",
          "Kirim nomor pesanan dan perubahan ke layanan bantuan. Periksa ketersediaan dan selisih harga sebelum mengonfirmasi.",
          "Hantar nombor tempahan dan perubahan kepada sokongan. Semak ketersediaan dan perbezaan harga sebelum mengesahkan.")
    }
    var documents: String { t("Документы поездки", "Travel documents", "Safar hujjatlari", "Сафар ҳужжатлари", "وثائق الرحلة", "Seyahat belgeleri", "Dokumen perjalanan", "Dokumen perjalanan") }
    var flights: String { t("Мои рейсы", "My flights", "Reyslarim", "Рейсларим", "رحلاتي الجوية", "Uçuşlarım", "Penerbangan saya", "Penerbangan saya") }
}
