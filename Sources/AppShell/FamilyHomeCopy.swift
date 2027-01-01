import Foundation

extension FamilyObserverCopy {
    var peopleTitle: String {
        text("Близкие",
             "Loved ones",
             "Yaqinlar",
             "Яқинлар",
             "الأحباب",
             "Yakınlarım",
             "Orang terdekat",
             "Orang tersayang")
    }
    var activeTrips: String {
        text("Поездки",
             "Trips",
             "Safarlar",
             "Сафарлар",
             "الرحلات",
             "Seyahatler",
             "Perjalanan",
             "Perjalanan")
    }
    var pastTrips: String {
        text("Завершённые поездки",
             "Past trips",
             "Yakunlangan safarlar",
             "Якунланган сафарлар",
             "الرحلات المكتملة",
             "Tamamlanan seyahatler",
             "Perjalanan selesai",
             "Perjalanan selesai")
    }
    var upNext: String {
        text("Ближайшее событие",
             "Up next",
             "Yaqin voqea",
             "Яқин воқеа",
             "الحدث التالي",
             "Sıradaki etkinlik",
             "Berikutnya",
             "Seterusnya")
    }
    var recentEvents: String {
        text("Последние события",
             "Recent events",
             "So‘nggi voqealar",
             "Сўнгги воқеалар",
             "آخر المستجدات",
             "Son gelişmeler",
             "Kabar terbaru",
             "Perkembangan terkini")
    }
    var allPeople: String {
        text("Все близкие",
             "All loved ones",
             "Barcha yaqinlar",
             "Барча яқинлар",
             "كل الأحباب",
             "Tüm yakınlar",
             "Semua orang terdekat",
             "Semua orang tersayang")
    }
    var gettingReady: String {
        text("Подготовка",
             "Preparing",
             "Tayyorgarlik",
             "Тайёргарлик",
             "الاستعداد",
             "Hazırlık",
             "Persiapan",
             "Persediaan")
    }
    var returningHome: String {
        text("Обратный путь",
             "Returning home",
             "Uyga qaytish",
             "Уйга қайтиш",
             "العودة إلى الديار",
             "Dönüş yolunda",
             "Perjalanan pulang",
             "Perjalanan pulang")
    }
    var duringTrip: String {
        text("В поездке",
             "On the trip",
             "Safarda",
             "Сафарда",
             "أثناء الرحلة",
             "Seyahatte",
             "Dalam perjalanan",
             "Dalam perjalanan")
    }
    var dayNumber: String {
        text("День",
             "Day",
             "Kun",
             "Кун",
             "اليوم",
             "Gün",
             "Hari",
             "Hari")
    }
    var daysLeft: String {
        text("Дней до поездки",
             "Days until the trip",
             "Safargacha kunlar",
             "Сафаргача кунлар",
             "أيام حتى الرحلة",
             "Seyahate kalan gün",
             "Hari menuju perjalanan",
             "Hari sebelum perjalanan")
    }
    var yourTime: String {
        text("У Вас",
             "Your time",
             "Sizning vaqtingiz",
             "Сизнинг вақтингиз",
             "بتوقيتك",
             "Yerel saatiniz",
             "Waktu Anda",
             "Waktu anda")
    }
    var tookOff: String {
        text("Рейс вылетел",
             "Flight departed",
             "Reys uchdi",
             "Рейс учди",
             "أقلعت الطائرة",
             "Uçak kalktı",
             "Pesawat berangkat",
             "Pesawat berlepas")
    }
    var flightLanded: String {
        text("Рейс приземлился",
             "Flight landed",
             "Samolyot qo‘ndi",
             "Самолёт қўнди",
             "هبطت الطائرة",
             "Uçak indi",
             "Pesawat mendarat",
             "Pesawat mendarat")
    }
    var plansChanged: String {
        text("Расписание изменилось",
             "Schedule changed",
             "Jadval o‘zgardi",
             "Жадвал ўзгарди",
             "تغيّر الموعد",
             "Program değişti",
             "Jadwal berubah",
             "Jadual berubah")
    }
    var flightData: String {
        text("Данные о рейсе",
             "Flight update",
             "Reys ma’lumoti",
             "Рейс маълумоти",
             "بيانات الرحلة الجوية",
             "Uçuş bilgisi",
             "Info penerbangan",
             "Maklumat penerbangan")
    }
    var newPlan: String {
        text("Изменение планов",
             "Plan update",
             "Reja o‘zgarishi",
             "Режа ўзгариши",
             "تعديل الخطة",
             "Plan değişikliği",
             "Perubahan rencana",
             "Perubahan rancangan")
    }
    var personalMessage: String {
        text("От паломника",
             "From the pilgrim",
             "Ziyoratchidan",
             "Зиёратчидан",
             "من المعتمر",
             "Umre yolcusundan",
             "Dari jemaah",
             "Daripada jemaah")
    }
    var arrivedMessage: String {
        text("Я на месте",
             "I’ve arrived",
             "Yetib keldim",
             "Етиб келдим",
             "لقد وصلت",
             "Vardım",
             "Saya sudah tiba",
             "Saya sudah tiba")
    }
    var okMessage: String {
        text("У меня всё хорошо",
             "I’m OK",
             "Hammasi yaxshi",
             "Ҳаммаси яхши",
             "أنا بخير",
             "İyiyim",
             "Saya baik-baik saja",
             "Saya baik-baik sahaja")
    }
    var helpMessage: String {
        text("Мне нужна помощь",
             "I need help",
             "Menga yordam kerak",
             "Менга ёрдам керак",
             "أحتاج إلى مساعدة",
             "Yardıma ihtiyacım var",
             "Saya perlu bantuan",
             "Saya perlukan bantuan")
    }
    var clearSignal: String {
        text("Убрать сообщение",
             "Clear message",
             "Xabarni olib tashlash",
             "Хабарни олиб ташлаш",
             "إزالة الرسالة",
             "Mesajı kaldır",
             "Hapus pesan",
             "Padam mesej")
    }
    var signalHint: String {
        text("Близкий увидит последнее сообщение при обновлении. Это не вызов экстренной службы.",
             "Your loved one sees the latest message on refresh. This does not call emergency services.",
             "Yaqiningiz so‘nggi xabarni yangilaganda ko‘radi. Bu favqulodda xizmat chaqiruvi emas.",
             "Яқинингиз сўнгги хабарни янгилаганда кўради. Бу фавқулодда хизмат чақируви эмас.",
             "يرى قريبك آخر رسالة عند التحديث. لا يتم الاتصال بالطوارئ.",
             "Yakınınız son mesajı yenileyince görür. Acil servis aranmaz.",
             "Pesan terbaru terlihat saat dimuat ulang. Ini bukan panggilan darurat.",
             "Mesej terkini dilihat selepas muat semula. Ini bukan panggilan kecemasan.")
    }
    var sendMessage: String {
        text("Отправить сообщение",
             "Send message",
             "Xabar yuborish",
             "Хабар юбориш",
             "إرسال رسالة",
             "Mesaj gönder",
             "Kirim pesan",
             "Hantar mesej")
    }
    var signalSaved: String {
        text("Сообщение обновлено",
             "Message updated",
             "Xabar yangilandi",
             "Хабар янгиланди",
             "تم تحديث الرسالة",
             "Mesaj güncellendi",
             "Pesan diperbarui",
             "Mesej dikemas kini")
    }
    var careAction: String {
        text("Написать в поддержку",
             "Contact support",
             "Yordamga yozish",
             "Ёрдамга ёзиш",
             "مراسلة الدعم",
             "Desteğe yaz",
             "Hubungi dukungan",
             "Hubungi sokongan")
    }
    var tripAlerts: String {
        text("Уведомления о поездках",
             "Trip notifications",
             "Safar bildirishnomalari",
             "Сафар билдиришномалари",
             "إشعارات الرحلات",
             "Seyahat bildirimleri",
             "Notifikasi perjalanan",
             "Pemberitahuan perjalanan")
    }
    var otherAlerts: String {
        text("Все уведомления приложения",
             "All app notifications",
             "Ilovadagi barcha xabarlar",
             "Иловадаги барча хабарлар",
             "كل إشعارات التطبيق",
             "Tüm uygulama bildirimleri",
             "Semua notifikasi aplikasi",
             "Semua pemberitahuan aplikasi")
    }
    var allowAlerts: String {
        text("Получать уведомления",
             "Receive notifications",
             "Bildirishnoma olish",
             "Билдиришнома олиш",
             "تلقي الإشعارات",
             "Bildirim al",
             "Terima notifikasi",
             "Terima pemberitahuan")
    }
    var alertHint: String {
        text("Напомним за 10 минут до события. Сообщения и изменения появляются при обновлении приложения.",
             "Reminders arrive 10 minutes before an event. Messages and changes appear when the app refreshes.",
             "Voqeadan 10 daqiqa oldin eslatamiz. O‘zgarish va xabarlar ilova yangilanganda ko‘rinadi.",
             "Воқеадан 10 дақиқа олдин эслатамиз. Ўзгариш ва хабарлар илова янгиланганда кўринади.",
             "نذكّرك قبل الموعد بعشر دقائق. تظهر الرسائل والتغييرات عند تحديث البيانات.",
             "Etkinlikten 10 dakika önce hatırlatırız. Mesajlar ve değişiklikler yenilemede görünür.",
             "Pengingat dikirim 10 menit sebelumnya. Pesan dan perubahan muncul saat aplikasi dimuat ulang.",
             "Peringatan dihantar 10 minit lebih awal. Mesej dan perubahan muncul apabila aplikasi dimuat semula.")
    }
    var alertDenied: String {
        text("Уведомления отключены в настройках устройства",
             "Notifications are off in device settings",
             "Qurilma sozlamalarida bildirishnomalar o‘chiq",
             "Қурилма созламаларида билдиришномалар ўчиқ",
             "الإشعارات معطلة في إعدادات الجهاز",
             "Cihazda bildirimler kapalı",
             "Notifikasi dinonaktifkan di perangkat",
             "Pemberitahuan dimatikan dalam tetapan peranti")
    }
    var alertBody: String {
        text("Откройте приложение, чтобы посмотреть событие.",
             "Open the app to view an event.",
             "Voqeani ko‘rish uchun ilovani oching.",
             "Воқеани кўриш учун иловани очинг.",
             "افتح التطبيق لعرض الحدث.",
             "Etkinliği görmek için uygulamayı açın.",
             "Buka aplikasi untuk melihat acara.",
             "Buka aplikasi untuk melihat acara.")
    }
    var eventGone: String {
        text("Событие больше недоступно",
             "This event is no longer available",
             "Voqea endi mavjud emas",
             "Воқеа энди мавжуд эмас",
             "لم يعد الحدث متاحًا",
             "Bu etkinlik artık kullanılamıyor",
             "Acara tidak lagi tersedia",
             "Acara tidak lagi tersedia")
    }
    var emptyAlerts: String {
        text("Пока нет уведомлений",
             "No notifications yet",
             "Hozircha bildirishnomalar yo‘q",
             "Ҳозирча билдиришномалар йўқ",
             "لا توجد إشعارات بعد",
             "Henüz bildirim yok",
             "Belum ada notifikasi",
             "Belum ada pemberitahuan")
    }
}

extension FamilyObserverCopy {
    var phoneReading: String {
        text("По геопозиции телефона",
             "Phone location",
             "Telefon joylashuvi",
             "Телефон жойлашуви",
             "بحسب موقع الهاتف",
             "Telefon konumu",
             "Lokasi ponsel",
             "Lokasi telefon")
    }
    var nearHotel: String {
        text("Телефон был рядом с отелем",
             "Phone was near the hotel",
             "Telefon mehmonxona yaqinida bo‘lgan",
             "Телефон меҳмонхона яқинида бўлган",
             "كان الهاتف بالقرب من الفندق",
             "Telefon otelin yakınındaydı",
             "Ponsel berada di dekat hotel",
             "Telefon berada berhampiran hotel")
    }
    var nearAirport: String {
        text("Телефон был рядом с аэропортом",
             "Phone was near the airport",
             "Telefon aeroport yaqinida bo‘lgan",
             "Телефон аэропорт яқинида бўлган",
             "كان الهاتف بالقرب من المطار",
             "Telefon havalimanı yakınındaydı",
             "Ponsel berada di dekat bandara",
             "Telefon berada berhampiran lapangan terbang")
    }
    var nearCity: String {
        text("Телефон был в районе города",
             "Phone was in the city area",
             "Telefon shahar atrofida bo‘lgan",
             "Телефон шаҳар атрофида бўлган",
             "كان الهاتف في محيط المدينة",
             "Telefon şehir civarındaydı",
             "Ponsel berada di sekitar kota",
             "Telefon berada di sekitar bandar")
    }
    var stopAllHint: String {
        text("Остановить для всех",
             "Stop for everyone",
             "Hamma uchun to‘xtatish",
             "Ҳамма учун тўхтатиш",
             "إيقاف المشاركة مع الجميع",
             "Herkes için durdur",
             "Hentikan untuk semua",
             "Hentikan untuk semua")
    }
    var pendingAsk: String {
        text("Запрос от близкого",
             "Request from a loved one",
             "Yaqiningizdan so‘rov",
             "Яқинингиздан сўров",
             "طلب من أحد أحبائك",
             "Yakınınızdan istek",
             "Permintaan dari orang terdekat",
             "Permintaan daripada orang tersayang")
    }
}

extension FamilyObserverCopy {
    var stopPendingHint: String {
        text("Ждём подтверждения остановки от сервера.",
             "Waiting for the server to confirm the stop.",
             "Uzatish to‘xtadi. Server tasdig‘i kutilmoqda.",
             "Узатиш тўхтади. Сервер тасдиғи кутилмоқда.",
             "توقّف الإرسال من هذا الجهاز. بانتظار تأكيد الخادم.",
             "Gönderim durdu. Sunucu onayı bekleniyor.",
             "Pengiriman berhenti. Menunggu konfirmasi server.",
             "Penghantaran dihentikan. Menunggu pengesahan pelayan.")
    }
}
