// Copy belongs to its video. Changing the order never changes the captions.
struct HomeStory: Identifiable, Hashable {
    let resource: String
    var id: String { resource }

    private struct Caption: Hashable, Sendable {
        let title: String
        let subtitle: String

        init(_ title: String, _ subtitle: String) {
            self.title = title
            self.subtitle = subtitle
        }
    }

    private let copy: StoryTranslations<Caption>

    func title(_ language: AppSettingsStore.Language) -> String {
        copy.value(language).title
    }

    func subtitle(_ language: AppSettingsStore.Language) -> String {
        copy.value(language).subtitle
    }

    static let all: [HomeStory] = [
        HomeStory(resource: "home-story-01", copy: .init(
            ru: .init("Однажды это будет не на экране.", "Вы будете здесь."),
            en: .init("One day, you’ll be here.", "You’ll see Makkah with your own eyes."),
            ar: .init("يومًا ما ستكون هنا", "وسترى مكة بعينيك."),
            tr: .init("Bir gün burada olacaksınız.", "Mekke’yi kendi gözlerinizle göreceksiniz."),
            id: .init("Suatu hari, Anda akan berada di sini.", "Menyaksikan Makkah dengan mata sendiri."),
            ms: .init("Suatu hari, anda akan berada di sini.", "Melihat Makkah dengan mata sendiri."),
            uz: .init("Bir kun siz ham shu yerda bo‘lasiz.", "Makkani o‘z ko‘zingiz bilan ko‘rasiz."),
            cy: .init("Бир кун сиз ҳам шу ерда бўласиз.", "Маккани ўз кўзингиз билан кўрасиз.")
        )),
        HomeStory(resource: "home-story-02", copy: .init(
            ru: .init("Дорога в Мекку", "Ещё немного, и вы увидите Каабу."),
            en: .init("On the way to Makkah", "Soon the Kaaba will come into view."),
            ar: .init("في الطريق إلى مكة", "بعد قليل ستظهر الكعبة أمامك."),
            tr: .init("Mekke yolunda", "Birazdan Kâbe’yi göreceksiniz."),
            id: .init("Menuju Makkah", "Sebentar lagi Ka’bah akan terlihat."),
            ms: .init("Menuju Makkah", "Sebentar lagi Kaabah akan kelihatan."),
            uz: .init("Makka yo‘lida", "Yana bir ozdan so‘ng Ka’bani ko‘rasiz."),
            cy: .init("Макка йўлида", "Яна бир оздан сўнг Каъбани кўрасиз.")
        )),
        HomeStory(resource: "home-story-03", copy: .init(
            ru: .init("Вечер у аль-Харама", "Свет минаретов отражается в мокром мраморе."),
            en: .init("Evening at Al-Haram", "Minaret lights shimmer on wet marble."),
            ar: .init("مساء في الحرم", "تنعكس أضواء المآذن على الرخام المبلّل بالمطر."),
            tr: .init("Harem’de akşam", "Minarelerin ışığı ıslak mermere yansıyor."),
            id: .init("Senja di Masjidil Haram", "Cahaya menara terpantul di marmer yang basah."),
            ms: .init("Senja di Masjidil Haram", "Cahaya menara terpantul pada marmar yang basah."),
            uz: .init("Masjidul Haromda oqshom", "Minoralar nuri nam marmarda aks etadi."),
            cy: .init("Масжидул Ҳаромда оқшом", "Миноралар нури нам мармарда акс этади.")
        )),
        HomeStory(resource: "home-story-04", copy: .init(
            ru: .init("У каждого здесь своя история.", "И своя молитва."),
            en: .init("Everyone here has a story.", "And a prayer of their own."),
            ar: .init("لكلّ من هنا حكاية", "ولكلّ قلب دعاء."),
            tr: .init("Burada herkesin bir hikâyesi var.", "Bir de kendine ait duası."),
            id: .init("Setiap orang di sini punya kisah.", "Dan doa masing-masing."),
            ms: .init("Setiap insan di sini ada kisahnya.", "Dan doanya sendiri."),
            uz: .init("Bu yerda har kimning o‘z hikoyasi bor.", "O‘z duosi ham."),
            cy: .init("Бу ерда ҳар кимнинг ўз ҳикояси бор.", "Ўз дуоси ҳам.")
        )),
        HomeStory(resource: "home-story-05", copy: .init(
            ru: .init("Здесь становится тише внутри.", "Даже в самом сердце Мекки."),
            en: .init("A quietness settles within.", "Even in the heart of Makkah."),
            ar: .init("هنا يسكن القلب", "حتى في زحام مكة."),
            tr: .init("Burada insanın içi dinginleşiyor.", "Mekke’nin kalabalığında bile."),
            id: .init("Di sini hati terasa tenang.", "Bahkan di tengah ramainya Makkah."),
            ms: .init("Di sini hati terasa tenang.", "Walau di tengah kesibukan Makkah."),
            uz: .init("Bu yerda ko‘ngil sokin tortadi.", "Hatto Makka gavjumligida ham."),
            cy: .init("Бу ерда кўнгил сокин тортади.", "Ҳатто Макка гавжумлигида ҳам.")
        )),
        HomeStory(resource: "home-story-07", copy: .init(
            ru: .init("Мекка с высоты", "Тысячи дорог ведут к Каабе."),
            en: .init("Makkah from above", "A thousand paths lead to the Kaaba."),
            ar: .init("مكة من السماء", "آلاف الدروب تقود إلى الكعبة."),
            tr: .init("Gökyüzünden Mekke", "Binlerce yol Kâbe’ye çıkıyor."),
            id: .init("Makkah dari atas", "Ribuan jalan menuju Ka’bah."),
            ms: .init("Makkah dari udara", "Beribu-ribu jalan menuju ke Kaabah."),
            uz: .init("Makkaga yuqoridan nazar", "Minglab yo‘llar Ka’baga eltadi."),
            cy: .init("Маккага юқоридан назар", "Минглаб йўллар Каъбага элтади.")
        )),
        HomeStory(resource: "home-story-08", copy: .init(
            ru: .init("А потом — Медина.", "Город, из которого сердце уезжает не сразу."),
            en: .init("And then, Madinah.", "A city that stays with you long after you leave."),
            ar: .init("ثمّ المدينة المنوّرة", "مدينة تغادرها ويبقى قلبك فيها."),
            tr: .init("Sonra Medine.", "Siz ayrılsanız da kalbinizin kaldığı şehir."),
            id: .init("Lalu, Madinah.", "Kota yang tetap di hati meski Anda sudah pergi."),
            ms: .init("Kemudian, Madinah.", "Kota yang kekal di hati setelah anda pulang."),
            uz: .init("Keyin esa Madina.", "Qaytganingizdan keyin ham qalbingizda yashaydi."),
            cy: .init("Кейин эса Мадина.", "Қайтганингиздан кейин ҳам қалбингизда яшайди.")
        ))
    ]
}

enum HomeStoryLabel {
    case watch, mute, unmute, close, play, pause, next, previous, stories

    func text(_ language: AppSettingsStore.Language) -> String {
        translations.value(language)
    }

    private var translations: StoryTranslations<String> {
        switch self {
        case .watch:
            return .init(ru: "Смотреть", en: "Watch", ar: "مشاهدة", tr: "İzle",
                         id: "Tonton", ms: "Tonton", uz: "Ko‘rish", cy: "Кўриш")
        case .mute:
            return .init(ru: "Выключить звук", en: "Mute", ar: "كتم الصوت", tr: "Sesi kapat",
                         id: "Bisukan", ms: "Senyapkan", uz: "Ovozni o‘chirish", cy: "Овозни ўчириш")
        case .unmute:
            return .init(ru: "Включить звук", en: "Unmute", ar: "تشغيل الصوت", tr: "Sesi aç",
                         id: "Aktifkan suara", ms: "Hidupkan bunyi", uz: "Ovozni yoqish", cy: "Овозни ёқиш")
        case .close:
            return .init(ru: "Закрыть", en: "Close", ar: "إغلاق", tr: "Kapat",
                         id: "Tutup", ms: "Tutup", uz: "Yopish", cy: "Ёпиш")
        case .play:
            return .init(ru: "Воспроизвести", en: "Play", ar: "تشغيل", tr: "Oynat",
                         id: "Putar", ms: "Mainkan", uz: "Ijro etish", cy: "Ижро этиш")
        case .pause:
            return .init(ru: "Пауза", en: "Pause", ar: "إيقاف مؤقت", tr: "Duraklat",
                         id: "Jeda", ms: "Jeda", uz: "Pauza", cy: "Пауза")
        case .next:
            return .init(ru: "Следующая история", en: "Next story", ar: "القصة التالية", tr: "Sonraki hikâye",
                         id: "Cerita berikutnya", ms: "Kisah seterusnya", uz: "Keyingi hikoya", cy: "Кейинги ҳикоя")
        case .previous:
            return .init(ru: "Предыдущая история", en: "Previous story", ar: "القصة السابقة", tr: "Önceki hikâye",
                         id: "Cerita sebelumnya", ms: "Kisah sebelumnya", uz: "Avvalgi hikoya", cy: "Аввалги ҳикоя")
        case .stories:
            return .init(ru: "Видеоистории", en: "Video stories", ar: "قصص مصوّرة", tr: "Video hikâyeleri",
                         id: "Cerita video", ms: "Kisah video", uz: "Videohikoyalar", cy: "Видеоҳикоялар")
        }
    }
}

// Named values make missing languages a compile-time error.
private struct StoryTranslations<Value: Hashable & Sendable>: Hashable, Sendable {
    let ru: Value
    let en: Value
    let ar: Value
    let tr: Value
    let id: Value
    let ms: Value
    let uz: Value
    let cy: Value

    func value(_ language: AppSettingsStore.Language) -> Value {
        switch language {
        case .russian: return ru
        case .english: return en
        case .arabic: return ar
        case .turkish: return tr
        case .indonesian: return id
        case .malay: return ms
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        }
    }
}
