import Foundation

/// Display copy only. Stable service IDs, routes and stored values are unchanged.
enum IumrahServiceLabels {
    static func sidebarTagline(_ l: AppSettingsStore.Language) -> String {
        switch l {
        case .russian: return "Платформа для создания динамических пакетов умры"
        case .english: return "A platform for building dynamic Umrah packages"
        case .uzbek: return "Dinamik umra paketlarini tuzish platformasi"
        case .uzbekCyrillic: return "Динамик умра пакетларини тузиш платформаси"
        case .turkish: return "Dinamik umre paketleri oluşturma platformu"
        case .arabic: return "منصة لإنشاء باقات عمرة ديناميكية"
        case .indonesian: return "Platform untuk menyusun paket umrah dinamis"
        case .malay: return "Platform untuk membina pakej umrah dinamik"
        }
    }

    static func smart(_ l: AppSettingsStore.Language) -> String {
        switch l {
        case .russian: return "Умный конфигуратор"
        case .english: return "Automatic trip planner"
        case .uzbek: return "Aqlli sayohat tuzuvchi"
        case .uzbekCyrillic: return "Ақлли саёҳат тузувчи"
        case .turkish: return "Akıllı seyahat planlayıcı"
        case .arabic: return "مخطط الرحلات الذكي"
        case .indonesian: return "Perencana perjalanan otomatis"
        case .malay: return "Perancang perjalanan automatik"
        }
    }
    static func advisor(_ l: AppSettingsStore.Language) -> String {
        switch l {
        case .russian: return "Голосовой гид умры"
        case .english: return "Umrah audio guide"
        case .uzbek: return "Umra ovozli gidi"
        case .uzbekCyrillic: return "Умра овозли гиди"
        case .turkish: return "Sesli umre rehberi"
        case .arabic: return "دليل العمرة الصوتي"
        case .indonesian: return "Panduan audio umrah"
        case .malay: return "Panduan audio umrah"
        }
    }
    static func rewards(_ l: AppSettingsStore.Language) -> String {
        switch l {
        case .russian: return "Бонусы"
        case .english: return "Travel benefits"
        case .uzbek: return "Bonuslar"
        case .uzbekCyrillic: return "Бонуслар"
        case .turkish: return "Seyahat avantajları"
        case .arabic: return "مزايا السفر"
        case .indonesian: return "Bonus perjalanan"
        case .malay: return "Bonus perjalanan"
        }
    }
    static func text(_ l: AppSettingsStore.Language, _ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        if let values = homePhrases[en] {
            switch l {
            case .turkish: return values[0]
            case .arabic: return values[1]
            case .indonesian: return values[2]
            case .malay: return values[3]
            default: break
            }
        }
        switch l {
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        case .english: return en
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian: return IndonesianLocalization.phrase(en)
        case .malay: return MalayLocalization.phrase(en)
        }
    }
    private static let homePhrases: [String: [String]] = [
        "Your journey starts here.": ["Yolculuğunuz burada başlıyor.", "تبدأ رحلتك هنا.", "Perjalanan Anda dimulai di sini.", "Perjalanan anda bermula di sini."],
        "Individual Umrah for the whole family.": ["Tüm aile için kişiye özel umre.", "عمرة خاصة لجميع أفراد العائلة.", "Umrah pribadi untuk seluruh keluarga.", "Umrah persendirian untuk seisi keluarga."],
        "Your home away from home.": ["Evinizden uzaktaki yuvanız.", "بيتك بعيدًا عن البيت.", "Rumah kedua Anda.", "Rumah kedua anda."],
        "Stay in Makkah and Madinah.": ["Mekke ve Medine’de konaklama.", "الإقامة في مكة والمدينة.", "Menginap di Makkah dan Madinah.", "Penginapan di Makkah dan Madinah."],
        "Your flights.": ["Uçuşlarınız.", "رحلاتك الجوية.", "Penerbangan Anda.", "Penerbangan anda."],
        "Choose flights for your trip.": ["Seyahatiniz için uçuş seçin.", "اختر رحلات الطيران المناسبة لك.", "Pilih penerbangan untuk perjalanan Anda.", "Pilih penerbangan untuk perjalanan anda."],
        "Your transport.": ["Ulaşımınız.", "تنقّلاتك.", "Transportasi Anda.", "Pengangkutan anda."],
        "Private transfers.": ["Özel transferler.", "تنقّلات خاصة.", "Antar jemput pribadi.", "Pemindahan persendirian."],
        "Personal assistance.": ["Kişisel destek.", "مساعدة شخصية.", "Pendampingan pribadi.", "Bantuan peribadi."],
        "Guides and the iumrah team.": ["Rehberler ve iumrah ekibi.", "المرشدون وفريق iumrah.", "Pemandu dan tim iumrah.", "Pembimbing dan pasukan iumrah."],
        "Your individual package.": ["Size özel paket.", "باقتك الخاصة.", "Paket pribadi Anda.", "Pakej peribadi anda."],
        "All selected services in one place.": ["Seçtiğiniz tüm hizmetler tek yerde.", "جميع الخدمات المختارة في مكان واحد.", "Semua layanan pilihan di satu tempat.", "Semua perkhidmatan pilihan di satu tempat."],
        "Your Umrah. Your way.": ["Sizin umreniz. Sizin yolunuz.", "عمرتك بطريقتك.", "Umrah Anda. Cara Anda.", "Umrah anda. Cara anda."],
        "Together with those you love.": ["Sevdiklerinizle birlikte.", "مع من تحب.", "Bersama orang tersayang.", "Bersama orang tersayang."],
        "Your entire journey. One place.": ["Tüm seyahatiniz tek yerde.", "رحلتك كاملة في مكان واحد.", "Seluruh perjalanan di satu tempat.", "Seluruh perjalanan di satu tempat."],
        "Your Umrah route": ["Umre rotanız", "مسار العمرة", "Rute umrah Anda", "Laluan umrah anda"],
        "Makkah only": ["Sadece Mekke", "مكة فقط", "Makkah saja", "Makkah sahaja"],
        "Makkah + Madinah": ["Mekke + Medine", "مكة + المدينة", "Makkah + Madinah", "Makkah + Madinah"],
        "First arrival airport": ["İlk varış havalimanı", "مطار الوصول الأول", "Bandara kedatangan pertama", "Lapangan terbang ketibaan pertama"],
        "Choose travel dates": ["Seyahat tarihlerini seçin", "اختر تواريخ السفر", "Pilih tanggal perjalanan", "Pilih tarikh perjalanan"],
        "Continue to hotels": ["Otellere geç", "المتابعة إلى الفنادق", "Lanjut ke hotel", "Teruskan ke hotel"],
        "Find flights": ["Uçuş ara", "ابحث عن رحلات", "Cari penerbangan", "Cari penerbangan"],
        "Meet the iumrah team": ["iumrah ekibiyle tanışın", "تعرّف على فريق iumrah", "Kenali tim iumrah", "Kenali pasukan iumrah"],
        "Travelers": ["Yolcular", "المسافرون", "Penumpang", "Penumpang"],
        "Departure": ["Gidiş", "المغادرة", "Keberangkatan", "Berlepas"],
        "Return": ["Dönüş", "العودة", "Pulang", "Pulang"],
        "Jeddah": ["Cidde", "جدة", "Jeddah", "Jeddah"],
        "Madinah": ["Medine", "المدينة المنورة", "Madinah", "Madinah"],
        "Economy": ["Ekonomi", "الاقتصادية", "Ekonomi", "Ekonomi"],
        "Premium economy": ["Premium ekonomi", "السياحية الممتازة", "Ekonomi premium", "Ekonomi premium"],
        "Business": ["Business", "درجة الأعمال", "Bisnis", "Perniagaan"],
        "First": ["Birinci sınıf", "الدرجة الأولى", "Kelas satu", "Kelas pertama"],
        "Choose airport": ["Havalimanı seç", "اختر المطار", "Pilih bandara", "Pilih lapangan terbang"],
        "Local time": ["Yerel saat", "التوقيت المحلي", "Waktu setempat", "Waktu tempatan"],
        "Departures": ["Giden uçuşlar", "المغادرة", "Keberangkatan", "Berlepas"],
        "Arrivals": ["Gelen uçuşlar", "الوصول", "Kedatangan", "Ketibaan"],
        "Flight, city or airline": ["Uçuş, şehir veya havayolu", "الرحلة أو المدينة أو شركة الطيران", "Penerbangan, kota atau maskapai", "Penerbangan, bandar atau syarikat penerbangan"],
        "Filters": ["Filtreler", "عوامل التصفية", "Filter", "Penapis"],
        "Reset": ["Sıfırla", "إعادة ضبط", "Atur ulang", "Tetapkan semula"],
        "Live flight information is unavailable": ["Canlı uçuş bilgileri kullanılamıyor", "معلومات الرحلات المباشرة غير متاحة", "Informasi penerbangan langsung tidak tersedia", "Maklumat penerbangan langsung tidak tersedia"],
        "Check the schedule with your airline or airport.": ["Uçuş saatlerini havayolundan veya havalimanından kontrol edin.", "تحقق من المواعيد لدى شركة الطيران أو المطار.", "Periksa jadwal dengan maskapai atau bandara.", "Semak jadual dengan syarikat penerbangan atau lapangan terbang."],
        "Refresh board": ["Panoyu yenile", "تحديث اللوحة", "Perbarui papan", "Muat semula papan"],
        "My flights only": ["Yalnızca uçuşlarım", "رحلاتي فقط", "Hanya penerbangan saya", "Penerbangan saya sahaja"],
        "Search airports": ["Havalimanı ara", "ابحث عن مطار", "Cari bandara", "Cari lapangan terbang"],
        "Airports": ["Havalimanları", "المطارات", "Bandara", "Lapangan terbang"],
        "Pin airport": ["Havalimanını sabitle", "تثبيت المطار", "Sematkan bandara", "Sematkan lapangan terbang"],
        "Unpin airport": ["Sabitlemeyi kaldır", "إلغاء تثبيت المطار", "Lepas sematan bandara", "Nyahsemat lapangan terbang"],
        "My trips": ["Seyahatlerim", "رحلاتي", "Perjalanan saya", "Perjalanan saya"],
        "Umrah guide": ["Umre rehberi", "دليل العمرة", "Panduan umrah", "Panduan umrah"],
        "Pinned": ["Sabitlenenler", "المثبتة", "Disematkan", "Disematkan"],
        "Show all": ["Tümünü göster", "عرض الكل", "Lihat semua", "Lihat semua"],
        "Recent": ["Son işlemler", "الأخيرة", "Terbaru", "Terkini"],
        "No saved trips": ["Kayıtlı seyahat yok", "لا توجد رحلات محفوظة", "Tidak ada perjalanan tersimpan", "Tiada perjalanan disimpan"],
        "No recent activity yet": ["Henüz son işlem yok", "لا يوجد نشاط حديث", "Belum ada aktivitas terbaru", "Belum ada aktiviti terkini"],
        "All activity": ["Tüm geçmiş", "كل النشاط", "Semua aktivitas", "Semua aktiviti"],
        "Create trip": ["Seyahat oluştur", "إنشاء رحلة", "Buat perjalanan", "Cipta perjalanan"],
        "Saved trip": ["Kayıtlı seyahat", "رحلة محفوظة", "Perjalanan tersimpan", "Perjalanan disimpan"],
        "Why we created iumrah": ["iumrah neden kuruldu", "لماذا أنشأنا iumrah", "Mengapa kami membuat iumrah", "Mengapa kami mencipta iumrah"],
        "Our mission": ["Misyonumuz", "رسالتنا", "Misi kami", "Misi kami"],
        "Our geography": ["Hizmet bölgelerimiz", "مناطق خدماتنا", "Wilayah layanan kami", "Kawasan perkhidmatan kami"],
        "Uzbekistan, Tashkent": ["Özbekistan, Taşkent", "أوزبكستان، طشقند", "Uzbekistan, Tashkent", "Uzbekistan, Tashkent"],
        "Saudi Arabia, Makkah and Madinah": ["Suudi Arabistan, Mekke ve Medine", "السعودية، مكة والمدينة", "Arab Saudi, Makkah dan Madinah", "Arab Saudi, Makkah dan Madinah"],
        "We build technology to help families perform Umrah independently, thoughtfully and with less difficulty.": ["Ailelerin umrelerini bağımsız, bilinçli ve daha kolay yapmalarına yardımcı olan teknolojiler geliştiriyoruz.", "نطور تقنيات تساعد الأسر على أداء العمرة باستقلالية ووعي ويسر.", "Kami mengembangkan teknologi agar keluarga dapat berumrah secara mandiri, terencana, dan lebih mudah.", "Kami membangunkan teknologi agar keluarga dapat menunaikan umrah secara sendiri, terancang dan lebih mudah."],
        "Make journeys to holy places more accessible, transparent and flexible, so pilgrims can focus on worship.": ["Kutsal yerlere yolculukları daha erişilebilir, şeffaf ve esnek kılmak; böylece hacılar ibadete odaklanabilir.", "نجعل السفر إلى الأماكن المقدسة أسهل وأكثر شفافية ومرونة ليتفرغ المعتمرون للعبادة.", "Memudahkan perjalanan ke tempat suci agar lebih transparan dan fleksibel sehingga jemaah dapat fokus beribadah.", "Memudahkan perjalanan ke tempat suci agar lebih telus dan fleksibel supaya jemaah dapat menumpukan perhatian pada ibadah."],
        "Serving pilgrims for 3–5 years": ["3–5 yıldır umrecilere hizmet ediyoruz", "نخدم المعتمرين منذ ٣–٥ سنوات", "Melayani jemaah selama 3–5 tahun", "Berkhidmat kepada jemaah selama 3–5 tahun"],
        "Meet the guides": ["Rehberlerle tanışın", "تعرف على المرشدين", "Kenali pemandu kami", "Kenali pembimbing kami"],
        "Platform": ["Platform", "المنصة", "Platform", "Platform"],
        "Plan Umrah": ["Umreyi planla", "خطط لعمرتك", "Rencanakan umrah", "Rancang umrah"],
        "Flights": ["Uçuşlar", "الرحلات الجوية", "Penerbangan", "Penerbangan"],
        "Hotels": ["Oteller", "الفنادق", "Hotel", "Hotel"],
        "Trips": ["Seyahatler", "الرحلات", "Perjalanan", "Perjalanan"],
        "Services": ["Hizmetler", "الخدمات", "Layanan", "Perkhidmatan"],
        "Transfer": ["Transfer", "النقل", "Transportasi", "Pengangkutan"],
        "Guides": ["Rehberler", "المرشدون", "Pemandu", "Pembimbing"],
        "Support": ["Destek", "الدعم", "Dukungan", "Sokongan"],
        "Information and policies": ["Bilgi ve politikalar", "المعلومات والسياسات", "Informasi dan kebijakan", "Maklumat dan dasar"],
        "About": ["Hakkında", "نبذة عن المشروع", "Tentang proyek", "Tentang projek"],
        "Help center": ["Yardım merkezi", "مركز المساعدة", "Pusat bantuan", "Pusat bantuan"],
        "Contacts": ["İletişim", "التواصل", "Kontak", "Hubungan"],
        "© 2026. All rights reserved.": ["© 2026. Tüm hakları saklıdır.", "© 2026. جميع الحقوق محفوظة.", "© 2026. Hak cipta dilindungi.", "© 2026. Hak cipta terpelihara."],
        "Your account": ["Hesabınız", "حسابك", "Akun Anda", "Akaun anda"],
        "Sign in": ["Giriş yap", "تسجيل الدخول", "Masuk", "Log masuk"],
        "Personal space": ["Kişisel alan", "مساحتك الشخصية", "Ruang pribadi", "Ruang peribadi"],
        "Saved journeys": ["Kayıtlı seyahatler", "الرحلات المحفوظة", "Perjalanan tersimpan", "Perjalanan disimpan"],
        "Recent activity": ["Son etkinlikler", "النشاط الأخير", "Aktivitas terbaru", "Aktiviti terkini"],
        "Manage recommendations": ["Önerileri yönet", "إدارة التوصيات", "Kelola rekomendasi", "Urus cadangan"],
        "Personal data": ["Kişisel veriler", "البيانات الشخصية", "Data pribadi", "Data peribadi"],
        "Balance and payments": ["Bakiye ve ödemeler", "الرصيد والمدفوعات", "Saldo dan pembayaran", "Baki dan pembayaran"],
        "Referrals": ["Davetler", "الدعوات", "Undangan", "Jemputan"],
        "Notifications": ["Bildirimler", "الإشعارات", "Notifikasi", "Pemberitahuan"],
        "Settings": ["Ayarlar", "الإعدادات", "Pengaturan", "Tetapan"],
        "Language": ["Dil", "اللغة", "Bahasa", "Bahasa"],
        "Appearance": ["Görünüm", "المظهر", "Tampilan", "Penampilan"],
        "Security": ["Güvenlik", "الأمان", "Keamanan", "Keselamatan"],
        "Help and information": ["Yardım ve bilgi", "المساعدة والمعلومات", "Bantuan dan informasi", "Bantuan dan maklumat"],
        "Mobile internet": ["Mobil internet", "إنترنت الهاتف", "Internet seluler", "Internet mudah alih"],
        "Contact us": ["Bize ulaşın", "تواصل معنا", "Hubungi kami", "Hubungi kami"],
        "About iumrah": ["iumrah hakkında", "عن iumrah", "Tentang iumrah", "Tentang iumrah"],
        "Share app": ["Uygulamayı paylaş", "مشاركة التطبيق", "Bagikan aplikasi", "Kongsi aplikasi"],
        "Find a journey that suits your preferences.": ["Tercihlerinize uygun bir seyahat bulun.", "اعثر على رحلة تناسب تفضيلاتك.", "Temukan perjalanan sesuai preferensi Anda.", "Cari perjalanan yang sesuai dengan pilihan anda."],
        "Benefits and offers": ["Avantajlar ve teklifler", "المزايا والعروض", "Manfaat dan penawaran", "Manfaat dan tawaran"],
        "Your benefits": ["Avantajlarınız", "مزاياك", "Manfaat Anda", "Manfaat anda"],
        "Explore loyalty program details": ["Sadakat programı koşullarını inceleyin", "اطلع على تفاصيل برنامج الولاء", "Lihat ketentuan program loyalitas", "Lihat syarat program kesetiaan"],
        "Invite a friend": ["Bir arkadaşınızı davet edin", "ادع صديقًا", "Undang teman", "Jemput rakan"],
        "See referral conditions": ["Davet koşullarını inceleyin", "اطلع على شروط الدعوة", "Lihat syarat undangan", "Lihat syarat jemputan"],
        "Offers": ["Teklifler", "العروض", "Penawaran", "Tawaran"],
        "Special offers": ["Özel teklifler", "عروض خاصة", "Penawaran khusus", "Tawaran istimewa"],
        "Explore available benefits": ["Mevcut avantajları keşfedin", "اكتشف المزايا المتاحة", "Jelajahi manfaat yang tersedia", "Terokai manfaat yang tersedia"],
        "Open audio guide": ["Sesli rehberi aç", "افتح الدليل الصوتي", "Buka panduan audio", "Buka panduan audio"],
        "Why iumrah?": ["Neden iumrah?", "لماذا iumrah؟", "Mengapa iumrah?", "Mengapa iumrah?"],
    ]
}
