/// Copy for the same two destinations on first launch, in the sidebar and
/// during the transition. The active locale comes from the in-app selector.
enum FamilyModeCopy {
    typealias Language = AppSettingsStore.Language

    static func title(_ mode: FamilyMode, _ language: Language) -> String {
        switch mode {
        case .pilgrim:
            return IumrahNavigationCopy.text(language,
                "Мои поездки", "My trips", "Safarlarim", "Сафарларим",
                "رحلاتي", "Seyahatlerim", "Perjalanan saya", "Perjalanan saya")
        case .observer:
            return IumrahNavigationCopy.text(language,
                "Мои близкие", "My loved ones", "Yaqinlarim", "Яқинларим",
                "أحبائي", "Yakınlarım", "Orang terdekat saya", "Orang tersayang saya")
        }
    }

    static func locator(_ language: Language) -> String {
        IumrahNavigationCopy.text(language, "Локатор", "Locator", "Lokator", "Локатор",
                                  "الموقع", "Konum", "Lokasi", "Lokasi")
    }

    static func modeLabel(_ language: Language) -> String {
        IumrahNavigationCopy.text(language, "Режим приложения", "App mode", "Ilova rejimi", "Илова режими",
                                  "وضع التطبيق", "Uygulama modu", "Mode aplikasi", "Mod aplikasi")
    }

    static func welcome(_ language: Language) -> String {
        IumrahNavigationCopy.text(language,
            "Как Вы хотите использовать iumrah?", "How would you like to use iumrah?",
            "iumrah’dan qanday foydalanmoqchisiz?", "iumrah’дан қандай фойдаланмоқчисиз?",
            "كيف تود استخدام \u{2066}iumrah\u{2069}؟", "iumrah’ı nasıl kullanmak istersiniz?",
            "Bagaimana Anda ingin menggunakan iumrah?", "Bagaimana anda ingin menggunakan iumrah?")
    }

    static func choice(_ mode: FamilyMode, _ language: Language) -> String {
        switch mode {
        case .pilgrim:
            return IumrahNavigationCopy.text(language,
                "Я планирую умру", "I’m planning my Umrah",
                "Umraga borishni rejalashtiryapman", "Умрага боришни режалаштиряпман",
                "أخطط لأداء العمرة", "Umreye gitmeyi planlıyorum",
                "Saya merencanakan umrah", "Saya merancang untuk menunaikan umrah")
        case .observer:
            return IumrahNavigationCopy.text(language,
                "Мои близкие едут на умру", "My loved ones are going on Umrah",
                "Yaqinlarim umraga ketishyapti", "Яқинларим умрага кетишяпти",
                "أحبائي ذاهبون لأداء العمرة", "Yakınlarım umreye gidiyor",
                "Orang terdekat saya akan umrah", "Orang tersayang saya akan menunaikan umrah")
        }
    }

    static func detail(_ mode: FamilyMode, _ language: Language) -> String {
        switch mode {
        case .pilgrim:
            return IumrahNavigationCopy.text(language,
                "Подобрать перелёт, отели и услуги", "Choose flights, hotels and services",
                "Reyslar, mehmonxonalar va xizmatlarni tanlash", "Рейслар, меҳмонхоналар ва хизматларни танлаш",
                "اختيار الرحلات الجوية والفنادق والخدمات", "Uçuş, otel ve hizmet seçin",
                "Pilih penerbangan, hotel, dan layanan", "Pilih penerbangan, hotel dan perkhidmatan")
        case .observer:
            return IumrahNavigationCopy.text(language,
                "Следить за поездкой по приглашению", "Follow their trip by invitation",
                "Taklif orqali safarni kuzatish", "Таклиф орқали сафарни кузатиш",
                "متابعة رحلتهم عبر دعوة", "Davetle seyahatlerini takip edin",
                "Ikuti perjalanan mereka lewat undangan", "Ikuti perjalanan mereka melalui jemputan")
        }
    }

    static func signIn(_ language: Language) -> String {
        IumrahNavigationCopy.text(language, "Войти", "Sign in", "Kirish", "Кириш",
                                  "تسجيل الدخول", "Giriş yap", "Masuk", "Log masuk")
    }

    static func switching(_ mode: FamilyMode, _ language: Language) -> String {
        switch mode {
        case .pilgrim:
            return IumrahNavigationCopy.text(language,
                "Переключаемся в режим паломника", "Switching to pilgrim mode",
                "Ziyoratchi rejimiga o‘tilmoqda", "Зиёратчи режимига ўтилмоқда",
                "جارٍ الانتقال إلى وضع المعتمر", "Umreci moduna geçiliyor",
                "Beralih ke mode jemaah", "Beralih ke mod jemaah")
        case .observer:
            return IumrahNavigationCopy.text(language,
                "Переключаемся в режим наблюдателя", "Switching to observer mode",
                "Kuzatuvchi rejimiga o‘tilmoqda", "Кузатувчи режимига ўтилмоқда",
                "جارٍ الانتقال إلى وضع المتابعة", "Takip moduna geçiliyor",
                "Beralih ke mode pengamat", "Beralih ke mod pemerhati")
        }
    }
}
