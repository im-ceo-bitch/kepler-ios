import Foundation

extension FamilyObserverCopy {
    var radioFind: String { TogetherHomeCopy(language: language).nearby }
    var radioRequest: String {
        text("Предлагает найти друг друга", "Wants to find each other", "Bir-biringizni topishni taklif qilyapti", "Бир-бирингизни топишни таклиф қиляпти",
             "يرغب في بدء البحث المتبادل", "Birbirinizi bulmayı öneriyor", "Ingin saling menemukan", "Ingin saling mencari")
    }
    var radioWaiting: String {
        text("Ждём близкого", "Waiting for the other person", "Yaqiningiz kutilmoqda", "Яқинингиз кутилмоқда",
             "بانتظار قريبك", "Yakınınız bekleniyor", "Menunggu orang terdekat", "Menunggu orang tersayang")
    }
    var radioKeepOpen: String {
        text("Оставьте поиск открытым на обоих телефонах. Для связи нужен интернет.",
             "Keep search open on both phones. Both need an internet connection.",
             "Ikkala telefonda qidiruvni ochiq qoldiring. Internet kerak.",
             "Иккала телефонда қидирувни очиқ қолдиринг. Интернет керак.",
             "أبقِ البحث مفتوحًا على الهاتفين. يلزم اتصال بالإنترنت.",
             "Her iki telefonda da aramayı açık tutun. İnternet bağlantısı gerekir.",
             "Biarkan pencarian terbuka di kedua ponsel. Koneksi internet diperlukan.",
             "Pastikan carian dibuka pada kedua-dua telefon. Sambungan internet diperlukan.")
    }
    var radioLooking: String {
        text("Ищем сигнал", "Looking for a signal", "Signal qidirilmoqda", "Сигнал қидирилмоқда",
             "جارٍ البحث عن إشارة", "Sinyal aranıyor", "Mencari sinyal", "Mencari isyarat")
    }
    var radioBluetooth: String {
        text("Bluetooth показывает только силу сигнала. Она зависит от препятствий.",
             "Bluetooth shows signal strength only. Obstacles can affect it.",
             "Bluetooth faqat signal kuchini ko‘rsatadi. To‘siqlar unga ta’sir qiladi.",
             "Bluetooth фақат сигнал кучини кўрсатади. Тўсиқлар унга таъсир қилади.",
             "يعرض Bluetooth قوة الإشارة فقط، وقد تؤثر فيها العوائق.",
             "Bluetooth yalnızca sinyal gücünü gösterir. Engeller sinyali etkileyebilir.",
             "Bluetooth hanya menampilkan kekuatan sinyal. Penghalang dapat memengaruhinya.",
             "Bluetooth hanya menunjukkan kekuatan isyarat. Halangan boleh menjejaskannya.")
    }
    func radioStrength(_ strength: Int) -> String {
        switch strength {
        case 3: return text("Сильный сигнал", "Strong signal", "Kuchli signal", "Кучли сигнал", "إشارة قوية", "Güçlü sinyal", "Sinyal kuat", "Isyarat kuat")
        case 2: return text("Средний сигнал", "Moderate signal", "O‘rtacha signal", "Ўртача сигнал", "إشارة متوسطة", "Orta sinyal", "Sinyal sedang", "Isyarat sederhana")
        default: return text("Слабый сигнал", "Weak signal", "Kuchsiz signal", "Кучсиз сигнал", "إشارة ضعيفة", "Zayıf sinyal", "Sinyal lemah", "Isyarat lemah")
        }
    }
    func radioHeading(_ bearing: TogetherRadioReading.Bearing?) -> String {
        switch bearing {
        case .left: return text("Слева", "To your left", "Chapda", "Чапда", "إلى اليسار", "Solda", "Di kiri", "Di sebelah kiri")
        case .right: return text("Справа", "To your right", "O‘ngda", "Ўнгда", "إلى اليمين", "Sağda", "Di kanan", "Di sebelah kanan")
        case .straight: return text("Прямо перед Вами", "Straight ahead", "Oldingizda", "Олдингизда", "أمامك مباشرةً", "Tam karşıda", "Di depan", "Di hadapan")
        case .behind: return text("Позади Вас", "Behind you", "Orqangizda", "Орқангизда", "خلفك", "Arkanızda", "Di belakang", "Di belakang anda")
        case nil: return text("Направление пока неизвестно", "Direction not available yet", "Yo‘nalish hozircha noma’lum", "Йўналиш ҳозирча номаълум", "الاتجاه غير متاح بعد", "Yön henüz bilinmiyor", "Arah belum tersedia", "Arah belum diketahui")
        }
    }
    func radioDistance(_ meters: Double) -> String {
        Measurement(value: (meters * 10).rounded() / 10, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(Locale(identifier: language.localeIdentifier)))
    }
    var radioUnavailable: String {
        text("Поиск недоступен", "Search unavailable", "Qidiruv mavjud emas", "Қидирув мавжуд эмас",
             "البحث غير متاح", "Arama kullanılamıyor", "Pencarian tidak tersedia", "Carian tidak tersedia")
    }
    var radioSettings: String {
        text("Проверьте Bluetooth и разрешения. Можно воспользоваться картой или местом встречи.",
             "Check Bluetooth and permissions. You can also use the map or meeting point.",
             "Bluetooth va ruxsatlarni tekshiring. Xarita yoki uchrashuv joyidan ham foydalanishingiz mumkin.",
             "Bluetooth ва рухсатларни текширинг. Харита ёки учрашув жойидан ҳам фойдаланишингиз мумкин.",
             "تحقق من Bluetooth والأذونات. يمكنك أيضًا استخدام الخريطة أو نقطة اللقاء.",
             "Bluetooth ve izinleri kontrol edin. Haritayı veya buluşma noktasını da kullanabilirsiniz.",
             "Periksa Bluetooth dan izin. Anda juga dapat memakai peta atau titik temu.",
             "Semak Bluetooth dan kebenaran. Anda juga boleh menggunakan peta atau tempat pertemuan.")
    }
    var radioAlternative: String {
        text("Откройте карту или место встречи на странице «Близкие».",
             "Open the map or meeting point in Loved ones.",
             "Yaqinlar sahifasida xarita yoki uchrashuv joyini oching.",
             "Яқинлар саҳифасида харита ёки учрашув жойини очинг.",
             "افتح الخريطة أو نقطة اللقاء من صفحة الأحباء.",
             "Yakınlar sayfasında haritayı veya buluşma noktasını açın.",
             "Buka peta atau titik temu di halaman orang terdekat.",
             "Buka peta atau tempat pertemuan dalam halaman orang tersayang.")
    }
    var radioEnded: String {
        text("Поиск завершён", "Search ended", "Qidiruv tugadi", "Қидирув тугади",
             "انتهى البحث", "Arama sona erdi", "Pencarian selesai", "Carian tamat")
    }
    var radioCheck: String {
        text("Не удалось подтвердить связь. Проверьте интернет.",
             "Couldn’t verify the connection. Check your internet access.",
             "Aloqani tasdiqlab bo‘lmadi. Internetni tekshiring.",
             "Алоқани тасдиқлаб бўлмади. Интернетни текширинг.",
             "تعذّر تأكيد الاتصال. تحقق من اتصالك بالإنترنت.",
             "Bağlantı doğrulanamadı. İnternet bağlantınızı kontrol edin.",
             "Koneksi tidak dapat diverifikasi. Periksa internet Anda.",
             "Sambungan tidak dapat disahkan. Semak internet anda.")
    }
    var radioTimeout: String {
        text("Время поиска истекло", "Search timed out", "Qidiruv vaqti tugadi", "Қидирув вақти тугади",
             "انتهت مهلة البحث", "Arama süresi doldu", "Waktu pencarian habis", "Masa carian tamat")
    }
    var radioRetry: String {
        text("Повторить поиск", "Search again", "Qayta qidirish", "Қайта қидириш",
             "البحث مجددًا", "Tekrar ara", "Cari lagi", "Cari lagi")
    }
    var radioStop: String {
        text("Остановить поиск", "Stop searching", "Qidiruvni to‘xtatish", "Қидирувни тўхтатиш",
             "إيقاف البحث", "Aramayı durdur", "Hentikan pencarian", "Hentikan carian")
    }
    var radioAskSound: String {
        text("Попросить подать звук", "Request a sound", "Ovozli signal so‘rash", "Овозли сигнал сўраш",
             "طلب إصدار صوت", "Ses iste", "Minta bunyi", "Minta bunyi")
    }
    var radioSoundRequest: String {
        text("Просит подать звуковой сигнал", "Asks you to play a sound", "Ovozli signal berishingizni so‘rayapti", "Овозли сигнал беришингизни сўраяпти",
             "يطلب منك تشغيل صوت", "Ses çalmanızı istiyor", "Meminta Anda membunyikan ponsel", "Meminta anda memainkan bunyi")
    }
    var radioPlay: String {
        text("Воспроизвести звук", "Play sound", "Ovozni ijro etish", "Овозни ижро этиш",
             "تشغيل الصوت", "Ses çal", "Putar bunyi", "Mainkan bunyi")
    }
    var radioStopSound: String {
        text("Остановить звук", "Stop sound", "Ovozni to‘xtatish", "Овозни тўхтатиш",
             "إيقاف الصوت", "Sesi durdur", "Hentikan bunyi", "Hentikan bunyi")
    }
    var radioSoundError: String {
        text("Не удалось воспроизвести звук.", "Couldn’t play the sound.", "Ovozni ijro etib bo‘lmadi.", "Овозни ижро этиб бўлмади.",
             "تعذّر تشغيل الصوت.", "Ses çalınamadı.", "Bunyi tidak dapat diputar.", "Bunyi tidak dapat dimainkan.")
    }
}
