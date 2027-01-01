import Foundation

extension FamilyObserverCopy {
    var shareOnce: String {
        text("Отправить геопозицию один раз",
             "Send location once",
             "Joylashuvni bir marta yuborish",
             "Жойлашувни бир марта юбориш",
             "إرسال الموقع مرة واحدة",
             "Konumu bir kez gönder",
             "Kirim lokasi sekali",
             "Hantar lokasi sekali")
    }
    var pointNotice: String {
        text("Только этот человек увидит текущую точку. Она исчезнет через 24 часа или раньше, если доступ закончится.",
             "Only this person will see the current point. It expires after 24 hours or when access ends, whichever comes first.",
             "Hozirgi nuqtani faqat shu kishi ko‘radi. U 24 soatdan so‘ng yoki ruxsat tugaganda o‘chadi.",
             "Ҳозирги нуқтани фақат шу киши кўради. У 24 соатдан сўнг ёки рухсат тугаганда ўчади.",
             "سيرى هذا الشخص وحده موقعك الحالي. يختفي بعد ٢٤ ساعة أو عند انتهاء الإذن، أيهما أقرب.",
             "Mevcut konumu yalnızca bu kişi görür. En geç 24 saat içinde veya erişim bitince silinir.",
             "Hanya orang ini yang melihat titik saat ini. Titik hilang setelah 24 jam atau saat akses berakhir, mana yang lebih dulu.",
             "Hanya orang ini dapat melihat titik semasa. Titik hilang selepas 24 jam atau apabila akses tamat, yang mana lebih awal.")
    }
    var batteryNotice: String {
        text("Будет виден и заряд устройства.",
             "Your battery level will also be shared.",
             "Batareya quvvati ham ko‘rinadi.",
             "Батарея қуввати ҳам кўринади.",
             "سيظهر مستوى شحن البطارية أيضًا.",
             "Pil düzeyi de paylaşılır.",
             "Daya baterai juga dibagikan.",
             "Tahap bateri turut dikongsi.")
    }
    var pointSent: String {
        text("Геопозиция отправлена",
             "Location sent",
             "Joylashuv yuborildi",
             "Жойлашув юборилди",
             "تم إرسال الموقع",
             "Konum gönderildi",
             "Lokasi terkirim",
             "Lokasi dihantar")
    }
    var fixUnavailable: String {
        text("Не удалось определить геопозицию. Проверьте доступ в настройках iOS и попробуйте снова.",
             "Location unavailable. Check permission in iOS Settings and try again.",
             "Joylashuv aniqlanmadi. iOS sozlamalarini tekshirib, qayta urining.",
             "Жойлашув аниқланмади. iOS созламаларини текшириб, қайта урининг.",
             "تعذر تحديد الموقع. تحقّق من الإذن في إعدادات iOS وأعد المحاولة.",
             "Konum bulunamadı. iOS ayarlarını kontrol edip tekrar deneyin.",
             "Lokasi tidak tersedia. Periksa izin di pengaturan iOS dan coba lagi.",
             "Lokasi tidak tersedia. Semak kebenaran dalam tetapan iOS dan cuba semula.")
    }
    var afterCheck: String {
        text("Сначала близкий подтвердит, что приглашение приняли именно Вы.",
             "Your loved one will first confirm it’s you.",
             "Avval yaqiningiz sizni tasdiqlaydi.",
             "Аввал яқинингиз сизни тасдиқлайди.",
             "سيؤكد قريبك هويتك أولًا.",
             "Önce yakınınız sizi doğrulayacak.",
             "Orang terdekat akan mengonfirmasi identitas Anda dahulu.",
             "Orang tersayang akan mengesahkan identiti anda dahulu.")
    }
    var sharedNow: String {
        text("Доступные разделы",
             "Shared sections",
             "Mavjud bo‘limlar",
             "Мавжуд бўлимлар",
             "الأقسام المشتركة",
             "Paylaşılan bölümler",
             "Bagian yang dibagikan",
             "Bahagian yang dikongsi")
    }
    var scheduleOnly: String {
        text("По расписанию",
             "Scheduled",
             "Jadval bo‘yicha",
             "Жадвал бўйича",
             "حسب الجدول",
             "Planlanan",
             "Terjadwal",
             "Dijadualkan")
    }
    var updated: String {
        text("Обновлено",
             "Updated",
             "Yangilandi",
             "Янгиланди",
             "آخر تحديث",
             "Güncellendi",
             "Diperbarui",
             "Dikemas kini")
    }
    var lastFix: String {
        text("Последняя точка",
             "Last shared point",
             "Oxirgi nuqta",
             "Охирги нуқта",
             "آخر موقع",
             "Son konum",
             "Titik terakhir",
             "Titik terakhir")
    }
    var included: String {
        text("Включено",
             "Included",
             "Kiritilgan",
             "Киритилган",
             "مشمول",
             "Dahil",
             "Termasuk",
             "Termasuk")
    }
    var notIncluded: String {
        text("Не включено",
             "Not included",
             "Kiritilmagan",
             "Киритилмаган",
             "غير مشمول",
             "Dahil değil",
             "Tidak termasuk",
             "Tidak termasuk")
    }
    var originFlight: String {
        text("Вылет",
             "Departure",
             "Jo‘nash",
             "Жўнаш",
             "المغادرة",
             "Kalkış",
             "Keberangkatan",
             "Berlepas")
    }
    var endFlight: String {
        text("Прилёт",
             "Arrival",
             "Yetib kelish",
             "Етиб келиш",
             "الوصول",
             "Varış",
             "Kedatangan",
             "Ketibaan")
    }
    var checkInTime: String {
        text("Заселение",
             "Hotel check-in",
             "Joylashish",
             "Жойлашиш",
             "تسجيل الدخول",
             "Otele giriş",
             "Check-in hotel",
             "Daftar masuk hotel")
    }
    var checkOutTime: String {
        text("Выезд",
             "Hotel check-out",
             "Mehmonxonadan chiqish",
             "Меҳмонхонадан чиқиш",
             "تسجيل المغادرة",
             "Otelden çıkış",
             "Check-out hotel",
             "Daftar keluar hotel")
    }
    var boarding: String {
        text("Посадка",
             "Boarding",
             "Samolyotga chiqish",
             "Самолётга чиқиш",
             "الصعود للطائرة",
             "Uçağa biniş",
             "Naik pesawat",
             "Naik pesawat")
    }
    var airborne: String {
        text("В полёте",
             "In flight",
             "Parvozda",
             "Парвозда",
             "في الجو",
             "Uçuşta",
             "Dalam penerbangan",
             "Dalam penerbangan")
    }
    var landed: String {
        text("Приземлился",
             "Landed",
             "Qo‘ndi",
             "Қўнди",
             "هبطت الطائرة",
             "İndi",
             "Mendarat",
             "Mendarat")
    }
    var delayed: String {
        text("Задержан",
             "Delayed",
             "Kechikmoqda",
             "Кечикмоқда",
             "متأخرة",
             "Gecikti",
             "Tertunda",
             "Tertunda")
    }
    var cancelled: String {
        text("Отменён",
             "Cancelled",
             "Bekor qilingan",
             "Бекор қилинган",
             "ملغاة",
             "İptal edildi",
             "Dibatalkan",
             "Dibatalkan")
    }
    var diverted: String {
        text("Перенаправлен",
             "Diverted",
             "Yo‘nalishi o‘zgardi",
             "Йўналиши ўзгарди",
             "تم تحويل المسار",
             "Yönlendirildi",
             "Dialihkan",
             "Dialihkan")
    }
    var expected: String {
        text("Ожидается",
             "Expected",
             "Kutilmoqda",
             "Кутилмоқда",
             "متوقعة",
             "Bekleniyor",
             "Diperkirakan",
             "Dijangka")
    }
    var visa: String {
        text("Виза",
             "Visa",
             "Viza",
             "Виза",
             "تأشيرة",
             "Vize",
             "Visa",
             "Visa")
    }
    var meals: String {
        text("Питание",
             "Meals",
             "Ovqatlanish",
             "Овқатланиш",
             "وجبات",
             "Yemek",
             "Makanan",
             "Makanan")
    }
    var makkahVisit: String {
        text("Зиярат в Мекке",
             "Makkah Ziyarat",
             "Makkada ziyorat",
             "Маккада зиёрат",
             "زيارة مكة",
             "Mekke ziyareti",
             "Ziarah Makkah",
             "Ziarah Makkah")
    }
    var madinahVisit: String {
        text("Зиярат в Медине",
             "Madinah Ziyarat",
             "Madinada ziyorat",
             "Мадинада зиёрат",
             "زيارة المدينة",
             "Medine ziyareti",
             "Ziarah Madinah",
             "Ziarah Madinah")
    }
    var restrictedAccess: String {
        text("Доступ изменился. Обновите данные поездки.",
             "Access has changed. Refresh the trip.",
             "Ruxsat o‘zgardi. Safarni yangilang.",
             "Рухсат ўзгарди. Сафарни янгиланг.",
             "تغيّر الإذن. حدّث الرحلة.",
             "Erişim değişti. Yolculuğu yenileyin.",
             "Akses berubah. Muat ulang perjalanan.",
             "Akses berubah. Muat semula perjalanan.")
    }
}
