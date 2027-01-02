import Foundation

extension FamilyObserverCopy {
    var togetherPrivacy: String {
        text("Участники увидят Ваше имя, отметки и общее место встречи. Геопозиция выключена. Данные брони останутся у Вас.",
             "Members can see your name, updates and the meeting point. Location sharing is off. Your booking stays private.",
             "A’zolar ismingiz, belgilaringiz va uchrashuv joyini ko‘radi. Joylashuv o‘chirilgan. Bron maxfiy qoladi.",
             "Аъзолар исмингиз, белгиларингиз ва учрашув жойини кўради. Жойлашув ўчирилган. Брон махфий қолади.",
             "سيرى الأعضاء اسمك وتحديثاتك ونقطة اللقاء. مشاركة الموقع متوقفة وتبقى بيانات حجزك خاصة.",
             "Üyeler adını, güncellemelerini ve buluşma noktasını görür. Konum paylaşımı kapalıdır. Rezervasyonun gizli kalır.",
             "Anggota melihat nama, kabar, dan titik temu. Berbagi lokasi nonaktif. Pesanan Anda tetap pribadi.",
             "Ahli dapat melihat nama, kemas kini dan titik pertemuan. Perkongsian lokasi dimatikan. Tempahan anda kekal peribadi.")
    }
    var togetherName: String {
        text("Ваше имя (необязательно)", "Your name (optional)", "Ismingiz (ixtiyoriy)", "Исмингиз (ихтиёрий)",
             "اسمك (اختياري)", "Adın (isteğe bağlı)", "Nama Anda (opsional)", "Nama anda (pilihan)")
    }
    var togetherAdult: String {
        text("Принимая приглашение, Вы подтверждаете, что Вам исполнилось 18 лет.",
             "By accepting, you confirm you are at least 18.",
             "Taklifni qabul qilib, 18 yoshga to‘lganingizni tasdiqlaysiz.",
             "Таклифни қабул қилиб, 18 ёшга тўлганингизни тасдиқлайсиз.",
             "بقبول الدعوة، تؤكد أن عمرك 18 عامًا على الأقل.",
             "Kabul ederek 18 yaşını doldurduğunu onaylarsın.",
             "Dengan menerima, Anda menyatakan berusia 18 tahun atau lebih.",
             "Dengan menerima, anda mengesahkan umur anda sekurang-kurangnya 18 tahun.")
    }
    var chooseQR: String {
        text("Выбрать QR-код из Фото", "Choose QR code from Photos", "Rasmlardan QR-kodni tanlash", "Расмлардан QR-кодни танлаш",
             "اختيار رمز QR من الصور", "Fotoğraflardan QR kodu seç", "Pilih kode QR dari Foto", "Pilih kod QR daripada Foto")
    }
    var scanHelp: String {
        text("Разрешите доступ к камере в Настройках или выберите снимок с QR-кодом.",
             "Allow camera access in Settings or choose an image of the QR code.",
             "Sozlamalarda kameraga ruxsat bering yoki QR-kodli rasmni tanlang.",
             "Созламаларда камерага рухсат беринг ёки QR-кодли расмни танланг.",
             "اسمح بالوصول إلى الكاميرا من الإعدادات أو اختر صورة لرمز QR.",
             "Ayarlardan kameraya izin ver veya bir QR kodu görseli seç.",
             "Izinkan akses kamera di Pengaturan atau pilih foto kode QR.",
             "Benarkan akses kamera dalam Tetapan atau pilih imej kod QR.")
    }
    var oneUse: String {
        text("Для одного человека", "One person only", "Bir kishi uchun", "Бир киши учун",
             "لشخص واحد", "Tek kişilik", "Untuk satu orang", "Untuk seorang sahaja")
    }
}
