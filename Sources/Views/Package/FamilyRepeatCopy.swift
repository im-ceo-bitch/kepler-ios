import Foundation

struct FamilyRepeatCopy {
    let language: AppSettingsStore.Language
    var title: String {
        IumrahNavigationCopy.text(language,
            "Моя умра",
            "My Umrah",
            "Mening umram",
            "Менинг умрам",
            "عمرتي",
            "Umrem",
            "Umrah saya",
            "Umrah saya")
    }
    var intro: String {
        IumrahNavigationCopy.text(language,
            "Укажите свои даты и состав поездки. Мы проверим рейсы, отели и рассчитаем цену для Вас.",
            "Choose your own dates and travelers. We’ll check flights and rooms and calculate your price.",
            "Sana va yo‘lovchilarni tanlang. Reys va xonalarni tekshirib, narxingizni hisoblaymiz.",
            "Сана ва йўловчиларни танланг. Рейс ва хоналарни текшириб, нархингизни ҳисоблаймиз.",
            "حدّد التواريخ والمسافرين لنراجع الرحلات والغرف ونحسب السعر لك.",
            "Tarihleri ve yolcuları seçin. Uçuşları ve odaları kontrol edip fiyatınızı hesaplayacağız.",
            "Pilih tanggal dan jemaah. Kami akan memeriksa penerbangan dan kamar serta menghitung harga Anda.",
            "Pilih tarikh dan jemaah. Kami akan menyemak penerbangan dan bilik serta mengira harga anda.")
    }
    var returnAirport: String {
        IumrahNavigationCopy.text(language,
            "Обратный вылет",
            "Return airport",
            "Qaytish aeroporti",
            "Қайтиш аэропорти",
            "مطار العودة",
            "Dönüş havalimanı",
            "Bandara kembali",
            "Lapangan terbang pulang")
    }
    var age: String {
        IumrahNavigationCopy.text(language,
            "Возраст ребёнка",
            "Child’s age",
            "Bola yoshi",
            "Бола ёши",
            "عمر الطفل",
            "Çocuğun yaşı",
            "Usia anak",
            "Umur anak")
    }
    var infants: String {
        IumrahNavigationCopy.text(language,
            "На каждого младенца до 2 лет нужен взрослый.",
            "Each infant under 2 needs an adult.",
            "2 yoshgacha har bir bolaga bir katta kerak.",
            "2 ёшгача ҳар бир болага бир катта керак.",
            "كل رضيع دون العامين يحتاج إلى مرافق بالغ.",
            "2 yaşından küçük her bebek için bir yetişkin gerekir.",
            "Setiap bayi di bawah 2 tahun memerlukan pendamping dewasa.",
            "Setiap bayi bawah 2 tahun memerlukan seorang dewasa.")
    }
    var tryHotels: String {
        IumrahNavigationCopy.text(language,
            "Сначала проверить эти отели",
            "Check these hotels first",
            "Avval shu mehmonxonalarni tekshirish",
            "Аввал шу меҳмонхоналарни текшириш",
            "تحقّق من هذه الفنادق أولًا",
            "Önce bu otelleri kontrol et",
            "Cek hotel ini dahulu",
            "Semak hotel ini dahulu")
    }
    var otherHotels: String {
        IumrahNavigationCopy.text(language,
            "Категория для замены",
            "Class for alternatives",
            "Muqobil toifa",
            "Муқобил тоифа",
            "فئة البدائل",
            "Alternatif kategori",
            "Kelas alternatif",
            "Kelas alternatif")
    }
    var mealChoice: String {
        IumrahNavigationCopy.text(language,
            "Добавить питание",
            "Add meals",
            "Ovqat qo‘shish",
            "Овқат қўшиш",
            "إضافة وجبات",
            "Yemek ekle",
            "Tambah makan",
            "Tambah makanan")
    }
    var details: String {
        IumrahNavigationCopy.text(language,
            "Состав услуг и условия можно проверить до бронирования.",
            "Review included services and terms before booking.",
            "Bron qilishdan oldin xizmat va shartlarni tekshiring.",
            "Брон қилишдан олдин хизмат ва шартларни текширинг.",
            "راجع الخدمات والشروط قبل الحجز.",
            "Rezervasyondan önce hizmetleri ve koşulları inceleyin.",
            "Periksa layanan dan ketentuan sebelum memesan.",
            "Semak perkhidmatan dan syarat sebelum menempah.")
    }
    var check: String {
        IumrahNavigationCopy.text(language,
            "Проверить наличие и цену",
            "Check availability and price",
            "Mavjudlik va narxni tekshirish",
            "Мавжудлик ва нархни текшириш",
            "التحقق من التوفر والسعر",
            "Uygunluk ve fiyatı kontrol et",
            "Cek ketersediaan dan harga",
            "Semak ketersediaan dan harga")
    }
    var checking: String {
        IumrahNavigationCopy.text(language,
            "Проверяем наличие",
            "Checking availability",
            "Mavjudlik tekshirilmoqda",
            "Мавжудлик текширилмоқда",
            "نتحقق من التوفر",
            "Uygunluk kontrol ediliyor",
            "Memeriksa ketersediaan",
            "Menyemak ketersediaan")
    }
    var pricing: String {
        IumrahNavigationCopy.text(language,
            "Рассчитываем Вашу цену",
            "Calculating your price",
            "Narxingiz hisoblanmoqda",
            "Нархингиз ҳисобланмоқда",
            "نحسب السعر لك",
            "Fiyatınız hesaplanıyor",
            "Menghitung harga Anda",
            "Mengira harga anda")
    }
    var edit: String {
        IumrahNavigationCopy.text(language,
            "Изменить параметры",
            "Edit options",
            "Sozlamalarni o‘zgartirish",
            "Созламаларни ўзгартириш",
            "تعديل الخيارات",
            "Seçimleri düzenle",
            "Ubah pilihan",
            "Ubah pilihan")
    }
    var review: String {
        IumrahNavigationCopy.text(language,
            "Посмотреть мой пакет",
            "Review my package",
            "Paketimni ko‘rish",
            "Пакетимни кўриш",
            "عرض باقتي",
            "Paketimi incele",
            "Tinjau paket saya",
            "Semak pakej saya")
    }
    var total: String {
        IumrahNavigationCopy.text(language,
            "Ваш пакет за всех",
            "Your total for all travelers",
            "Jami barcha yo‘lovchilar uchun",
            "Жами барча йўловчилар учун",
            "الإجمالي لكل المسافرين",
            "Tüm yolcular için toplam",
            "Total semua jemaah",
            "Jumlah semua jemaah")
    }
    var changed: String {
        IumrahNavigationCopy.text(language,
            "Предлагаем замену",
            "Suggested replacement",
            "Muqobil taklif",
            "Муқобил таклиф",
            "بديل مقترح",
            "Önerilen alternatif",
            "Pengganti yang disarankan",
            "Pengganti dicadangkan")
    }
    var another: String {
        IumrahNavigationCopy.text(language,
            "Подобрать другой отель",
            "Find another hotel",
            "Boshqa mehmonxonani izlash",
            "Бошқа меҳмонхонани излаш",
            "البحث عن فندق آخر",
            "Başka otel bul",
            "Cari hotel lain",
            "Cari hotel lain")
    }
    var expired: String {
        IumrahNavigationCopy.text(language,
            "Цена требует новой проверки.",
            "Check the price again.",
            "Narxni qayta tekshiring.",
            "Нархни қайта текширинг.",
            "تحقق من السعر مرة أخرى.",
            "Fiyatı yeniden kontrol edin.",
            "Periksa kembali harga.",
            "Semak harga semula.")
    }
    var unpriced: String {
        IumrahNavigationCopy.text(language,
            "Для этого варианта не удалось подтвердить цену. Попробуйте снова или измените параметры.",
            "We couldn’t confirm this price. Retry or change your options.",
            "Narx tasdiqlanmadi. Qayta urining yoki parametrlarni o‘zgartiring.",
            "Нарх тасдиқланмади. Қайта урининг ёки параметрларни ўзгартиринг.",
            "تعذّر تأكيد السعر. أعد المحاولة أو عدّل الخيارات.",
            "Fiyat doğrulanamadı. Tekrar deneyin veya seçimleri değiştirin.",
            "Harga tidak terkonfirmasi. Coba lagi atau ubah pilihan.",
            "Harga belum disahkan. Cuba lagi atau ubah pilihan.")
    }
    var network: String {
        IumrahNavigationCopy.text(language,
            "Не удалось проверить наличие. Повторите поиск.",
            "Couldn’t check availability. Please retry.",
            "Mavjudlikni tekshirib bo‘lmadi. Qayta urining.",
            "Мавжудликни текшириб бўлмади. Қайта урининг.",
            "تعذّر التحقق من التوفر. أعد المحاولة.",
            "Uygunluk kontrol edilemedi. Tekrar deneyin.",
            "Tidak dapat memeriksa ketersediaan. Coba lagi.",
            "Tidak dapat menyemak ketersediaan. Cuba lagi.")
    }
    var noHotel: String {
        IumrahNavigationCopy.text(language,
            "Подходящих номеров не найдено. Измените даты или категорию отеля.",
            "No suitable rooms found. Change dates or hotel class.",
            "Mos xona topilmadi. Sana yoki mehmonxona toifasini o‘zgartiring.",
            "Мос хона топилмади. Сана ёки меҳмонхона тоифасини ўзгартиринг.",
            "لم نجد غرفًا مناسبة. غيّر التاريخ أو فئة الفندق.",
            "Uygun oda yok. Tarihleri veya otel sınıfını değiştirin.",
            "Kamar tidak ditemukan. Ubah tanggal atau kelas hotel.",
            "Tiada bilik sesuai. Ubah tarikh atau kelas hotel.")
    }
    var noFlight: String {
        IumrahNavigationCopy.text(language,
            "На эти даты нет подходящих рейсов. Выберите другие даты или аэропорт.",
            "No matching flights. Try other dates or an airport.",
            "Mos reys topilmadi. Sana yoki aeroportni almashtiring.",
            "Мос рейс топилмади. Сана ёки аэропортни алмаштиринг.",
            "لا توجد رحلات مناسبة. اختر تواريخ أو مطارًا آخر.",
            "Uygun uçuş yok. Başka tarih veya havalimanı deneyin.",
            "Tidak ada penerbangan cocok. Ubah tanggal atau bandara.",
            "Tiada penerbangan sesuai. Cuba tarikh atau lapangan terbang lain.")
    }
    var nearby: String {
        IumrahNavigationCopy.text(language,
            "Проверить другие даты",
            "Check nearby dates",
            "Boshqa sanalarni tekshirish",
            "Бошқа саналарни текшириш",
            "التحقق من مواعيد أخرى",
            "Yakın tarihleri kontrol et",
            "Cek tanggal lain",
            "Semak tarikh lain")
    }
    var invalid: String {
        IumrahNavigationCopy.text(language,
            "Проверьте аэропорт, даты и пассажиров.",
            "Check airport, dates and travelers.",
            "Aeroport, sana va yo‘lovchilarni tekshiring.",
            "Аэропорт, сана ва йўловчиларни текширинг.",
            "تحقّق من المطار والتواريخ والمسافرين.",
            "Havalimanını, tarihleri ve yolcuları kontrol edin.",
            "Periksa bandara, tanggal, dan jemaah.",
            "Semak lapangan terbang, tarikh dan jemaah.")
    }
}
