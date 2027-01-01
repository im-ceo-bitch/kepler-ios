import Foundation

extension FamilyObserverCopy {
    var sender: String {
        text("Отправитель", "From", "Yuboruvchi", "Юборувчи", "المرسِل", "Gönderen", "Dari", "Daripada")
    }
    var expires: String {
        text("Действует до", "Invitation expires", "Taklif muddati", "Таклиф муддати",
             "تنتهي الدعوة في", "Davetin son geçerlilik tarihi", "Undangan berakhir", "Jemputan tamat")
    }
    var accept: String {
        text("Принять приглашение", "Accept invitation", "Taklifni qabul qilish", "Таклифни қабул қилиш",
             "قبول الدعوة", "Daveti kabul et", "Terima undangan", "Terima jemputan")
    }
    var decline: String {
        text("Отклонить", "Decline", "Rad etish", "Рад этиш", "رفض", "Reddet", "Tolak", "Tolak")
    }
    var declineQuestion: String {
        text("Отклонить приглашение?", "Decline this invitation?", "Taklifni rad etasizmi?", "Таклифни рад этасизми?",
             "هل تريد رفض الدعوة؟", "Davet reddedilsin mi?", "Tolak undangan ini?", "Tolak jemputan ini?")
    }
    var addressed: String {
        text("Это личное приглашение. Чтобы принять его, войдите в аккаунт, на который оно отправлено.",
             "This invitation is personal. To accept, sign in to the account it was sent to.",
             "Bu shaxsiy taklif. Qabul qilish uchun taklif yuborilgan hisobga kiring.",
             "Бу шахсий таклиф. Қабул қилиш учун таклиф юборилган ҳисобга киринг.",
             "هذه دعوة خاصة. لقبولها، سجّل الدخول إلى الحساب الذي أُرسلت إليه.",
             "Bu davet kişiye özel. Kabul etmek için davetin gönderildiği hesaba giriş yapın.",
             "Undangan ini bersifat pribadi. Untuk menerimanya, masuk ke akun tujuan undangan.",
             "Jemputan ini khusus untuk penerimanya. Untuk menerimanya, log masuk ke akaun yang menerima jemputan.")
    }
    var otherAccount: String {
        text("Приглашение отправлено на другой аккаунт. Войдите в него и снова откройте ссылку.",
             "This invitation was sent to a different account. Sign in to that account and open the link again.",
             "Taklif boshqa hisobga yuborilgan. O‘sha hisobga kirib, havolani qayta oching.",
             "Таклиф бошқа ҳисобга юборилган. Ўша ҳисобга кириб, ҳаволани қайта очинг.",
             "أُرسلت الدعوة إلى حساب آخر. سجّل الدخول إلى ذلك الحساب وافتح الرابط من جديد.",
             "Davet başka bir hesaba gönderildi. O hesaba giriş yapıp bağlantıyı tekrar açın.",
             "Undangan dikirim ke akun lain. Masuk ke akun itu dan buka kembali tautannya.",
             "Jemputan dihantar ke akaun lain. Log masuk ke akaun tersebut dan buka semula pautan.")
    }
    var waiting: String {
        text("Ожидаем подтверждения", "Awaiting confirmation", "Tasdiqlash kutilmoqda", "Тасдиқлаш кутилмоқда",
             "بانتظار التأكيد", "Onay bekleniyor", "Menunggu konfirmasi", "Menunggu pengesahan")
    }
    var matchCode: String {
        text("Код для сверки", "Matching code", "Solishtirish kodi", "Солиштириш коди",
             "رمز المطابقة", "Eşleştirme kodu", "Kode pencocokan", "Kod padanan")
    }
    var compare: String {
        text("Позвоните близкому по знакомому номеру и сверьте код на двух экранах. Если цифры совпадают, попросите подтвердить доступ.",
             "Call your loved one on a number you know. Compare the codes on both screens. If they match, ask them to confirm access.",
             "Yaqiningizga tanish raqam orqali qo‘ng‘iroq qilib, ikkala ekrandagi kodni solishtiring. Raqamlar mos kelsa, ruxsatni tasdiqlashini so‘rang.",
             "Яқинингизга таниш рақам орқали қўнғироқ қилиб, иккала экрандаги кодни солиштиринг. Рақамлар мос келса, рухсатни тасдиқлашини сўранг.",
             "اتصل بقريبك على رقم تعرفه وقارنا الرمز على الشاشتين. إذا تطابقت الأرقام، فاطلب منه تأكيد الوصول.",
             "Yakınınızı bildiğiniz bir numaradan arayıp iki ekrandaki kodu karşılaştırın. Rakamlar aynıysa erişimi onaylamasını isteyin.",
             "Hubungi orang terdekat di nomor yang Anda kenal. Bandingkan kode di kedua layar. Jika sama, minta mereka mengonfirmasi akses.",
             "Hubungi orang tersayang melalui nombor yang anda kenali. Bandingkan kod pada kedua-dua skrin. Jika sepadan, minta mereka mengesahkan akses.")
    }
    var viewTrips: String {
        text("Перейти к поездкам", "View trips", "Safarlarni ko‘rish", "Сафарларни кўриш",
             "عرض الرحلات", "Seyahatleri gör", "Lihat perjalanan", "Lihat perjalanan")
    }
    var sharedTrip: String {
        text("Поездка близкого", "Shared trip", "Yaqiningizning safari", "Яқинингизнинг сафари",
             "رحلة قريبك", "Yakınınızın seyahati", "Perjalanan orang terdekat", "Perjalanan orang tersayang")
    }
    var refresh: String {
        text("Обновить", "Refresh", "Yangilash", "Янгилаш", "تحديث", "Yenile", "Muat ulang", "Muat semula")
    }
    var cancelRequest: String {
        text("Отменить запрос", "Cancel request", "So‘rovni bekor qilish", "Сўровни бекор қилиш",
             "إلغاء الطلب", "İsteği iptal et", "Batalkan permintaan", "Batalkan permintaan")
    }
    var leave: String {
        text("Перестать наблюдать", "Stop following", "Kuzatishni to‘xtatish", "Кузатишни тўхтатиш",
             "إيقاف المتابعة", "Takibi bırak", "Berhenti mengikuti", "Berhenti mengikuti")
    }
    var reconnect: String {
        text("Чтобы снова следить за этой поездкой, понадобится новое приглашение.",
             "You’ll need a new invitation to follow this trip again.",
             "Bu safarni qayta kuzatish uchun yangi taklif kerak bo‘ladi.",
             "Бу сафарни қайта кузатиш учун янги таклиф керак бўлади.",
             "ستحتاج إلى دعوة جديدة لمتابعة هذه الرحلة مرة أخرى.",
             "Bu seyahati tekrar takip etmek için yeni bir davet gerekir.",
             "Untuk mengikuti perjalanan ini lagi, Anda memerlukan undangan baru.",
             "Anda memerlukan jemputan baharu untuk mengikuti perjalanan ini semula.")
    }

    // A confirmed booking does not establish the payment method or whether a
    // balance remains. Keep this summary limited to the shared travel phase.
    func tripStatus(_ status: String) -> String {
        switch status {
        case "PAID", "BOOKING_CONFIRMED":
            return text("Бронирование подтверждено", "Booking confirmed", "Bron tasdiqlandi", "Брон тасдиқланди",
                        "تم تأكيد الحجز", "Rezervasyon onaylandı", "Pemesanan dikonfirmasi", "Tempahan disahkan")
        case "DOCUMENTS_READY", "READY_TO_TRAVEL":
            return text("Всё готово к поездке", "Ready to travel", "Safarga tayyor", "Сафарга тайёр",
                        "جاهز للسفر", "Seyahate hazır", "Siap berangkat", "Sedia untuk berlepas")
        case "IN_TRIP":
            return text("В поездке", "Travelling", "Safarda", "Сафарда", "في الرحلة",
                        "Seyahatte", "Sedang dalam perjalanan", "Sedang dalam perjalanan")
        default:
            return sharedTrip
        }
    }

    /// Trip days are calendar dates. A viewer west of UTC should never see
    /// yesterday's date or a raw server value when one of the days is invalid.
    func travelDates(_ item: FamilyAccessItem) -> String? {
        guard ["active", "completed"].contains(item.state), let zone = TimeZone(secondsFromGMT: 0),
              let first = item.startDate, let last = item.endDate,
              let start = IumrahDiscoveryPolicy.date(String(first.prefix(10)), timeZone: zone),
              let end = IumrahDiscoveryPolicy.date(String(last.prefix(10)), timeZone: zone),
              start <= end else { return nil }
        let format = DateIntervalFormatter()
        format.locale = Locale(identifier: language.localeIdentifier)
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = zone
        format.dateStyle = .medium
        format.timeStyle = .none
        return format.string(from: start, to: end)
    }
}
