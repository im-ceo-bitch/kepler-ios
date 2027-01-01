import Foundation

extension FamilyObserverCopy {
    var templateTitle: String {
        text("Сохранённые пакеты",
             "Saved packages",
             "Saqlangan paketlar",
             "Сақланган пакетлар",
             "الباقات المحفوظة",
             "Kayıtlı paketler",
             "Paket tersimpan",
             "Pakej disimpan")
    }
    var templateDetail: String {
        text("Состав пакета",
             "Package details",
             "Paket tarkibi",
             "Пакет таркиби",
             "تفاصيل الباقة",
             "Paket içeriği",
             "Isi paket",
             "Kandungan pakej")
    }
    var templateAction: String {
        text("Сохранить пакет",
             "Save package",
             "Paketni saqlash",
             "Пакетни сақлаш",
             "حفظ الباقة",
             "Paketi kaydet",
             "Simpan paket",
             "Simpan pakej")
    }
    var templateSuccess: String {
        text("Пакет сохранён",
             "Package saved",
             "Paket saqlandi",
             "Пакет сақланди",
             "تم حفظ الباقة",
             "Paket kaydedildi",
             "Paket disimpan",
             "Pakej disimpan")
    }
    var newUmrahAction: String {
        text("Организовать такую же умру",
             "Plan a similar Umrah",
             "Shunday umra rejalash",
             "Шундай умра режалаш",
             "التخطيط لعمرة مماثلة",
             "Benzer bir umre planla",
             "Rencanakan umrah serupa",
             "Rancang umrah serupa")
    }
    var templateHelp: String {
        text("Выберите свои даты и путешественников. Мы проверим наличие и рассчитаем новую цену.",
             "Choose your dates and travelers. We’ll check availability and calculate a new price.",
             "Sana va yo‘lovchilarni tanlang. Mavjudlikni tekshirib, yangi narxni hisoblaymiz.",
             "Сана ва йўловчиларни танланг. Мавжудликни текшириб, янги нархни ҳисоблаймиз.",
             "اختر تواريخك والمسافرين. سنتحقق من التوفر ونحسب السعر من جديد.",
             "Tarih ve yolcuları seçin. Müsaitliği kontrol edip yeni fiyatı hesaplayacağız.",
             "Pilih tanggal dan jemaah. Kami akan memeriksa ketersediaan dan menghitung harga baru.",
             "Pilih tarikh dan jemaah. Kami akan menyemak ketersediaan dan mengira harga baharu.")
    }
    var templateViewOnly: String {
        text("Паломник разрешил сохранить состав пакета только для просмотра.",
             "The pilgrim allowed saving this package for viewing only.",
             "Ziyoratchi paketni faqat ko‘rish uchun saqlashga ruxsat berdi.",
             "Зиёратчи пакетни фақат кўриш учун сақлашга рухсат берди.",
             "سمح المعتمر بحفظ الباقة للعرض فقط.",
             "Umre yolcusu bu paketin yalnızca görüntüleme amacıyla kaydedilmesine izin verdi.",
             "Jemaah mengizinkan paket ini disimpan hanya untuk dilihat.",
             "Jemaah membenarkan pakej ini disimpan untuk dilihat sahaja.")
    }
    var templateOnDevice: String {
        text("В разделе «Пакеты» на этом устройстве останется только разрешённый состав, без цен, дат и личных данных. Он сохранится и после закрытия доступа.",
             "Only shared options stay in Packages on this device. No prices, travel dates or personal data. The copy stays after access ends.",
             "Bu qurilmada «Paketlar» bo‘limida faqat ruxsat etilgan tarkib qoladi. Narx, sana va shaxsiy ma’lumotlar saqlanmaydi. Nusxa ruxsat tugagach ham qoladi.",
             "Бу қурилмада «Пакетлар» бўлимида фақат рухсат этилган таркиб қолади. Нарх, сана ва шахсий маълумотлар сақланмайди. Нусха рухсат тугагач ҳам қолади.",
             "تُحفظ الخيارات المسموحة في «الباقات» على هذا الجهاز فقط، دون أسعار أو تواريخ أو بيانات شخصية. تبقى النسخة بعد انتهاء الوصول.",
             "Bu cihazdaki Paketler bölümüne yalnızca izin verilen seçenekler kaydedilir. Fiyat, tarih ve kişisel bilgiler kaydedilmez. Erişim sona erse de kopya kalır.",
             "Hanya pilihan yang diizinkan disimpan di Paket pada perangkat ini, tanpa harga, tanggal, atau data pribadi. Salinan tetap ada setelah akses berakhir.",
             "Hanya pilihan yang dibenarkan disimpan dalam Pakej pada peranti ini, tanpa harga, tarikh atau data peribadi. Salinan kekal selepas akses tamat.")
    }
    var templateEmpty: String {
        text("В этой поездке пока нет доступных параметров для нового пакета.",
             "There are no shared options for a new package yet.",
             "Yangi paket uchun ochiq parametrlar hozircha yo‘q.",
             "Янги пакет учун очиқ параметрлар ҳозирча йўқ.",
             "لا توجد خيارات متاحة لباقة جديدة حتى الآن.",
             "Yeni paket için henüz paylaşılan seçenek yok.",
             "Belum ada pilihan yang dibagikan untuk paket baru.",
             "Belum ada pilihan yang dikongsi untuk pakej baharu.")
    }
    var templateMissing: String {
        text("Здесь появятся пакеты, которые Вы сохраните из поездок близких.",
             "Packages you save from loved ones’ trips will appear here.",
             "Yaqinlaringiz safarlaridan saqlagan paketlaringiz shu yerda chiqadi.",
             "Яқинларингиз сафарларидан сақлаган пакетларингиз шу ерда чиқади.",
             "ستظهر هنا الباقات التي تحفظها من رحلات أحبائك.",
             "Yakınlarınızın seyahatlerinden kaydettiğiniz paketler burada görünür.",
             "Paket yang Anda simpan dari perjalanan orang terdekat akan muncul di sini.",
             "Pakej yang anda simpan daripada perjalanan orang tersayang akan muncul di sini.")
    }
    var templateOffline: String {
        text("Не удалось открыть сохранённые пакеты. Попробуйте ещё раз.",
             "Couldn’t open saved packages. Try again.",
             "Saqlangan paketlar ochilmadi. Qayta urining.",
             "Сақланган пакетлар очилмади. Қайта урининг.",
             "تعذر فتح الباقات المحفوظة. حاول مرة أخرى.",
             "Kayıtlı paketler açılamadı. Tekrar deneyin.",
             "Paket tersimpan tidak dapat dibuka. Coba lagi.",
             "Pakej disimpan tidak dapat dibuka. Cuba lagi.")
    }
    var templateFailed: String {
        text("Не удалось сохранить пакет на устройстве. Попробуйте ещё раз.",
             "Couldn’t save the package on this device. Try again.",
             "Paketni saqlab bo‘lmadi. Qayta urining.",
             "Пакетни сақлаб бўлмади. Қайта урининг.",
             "تعذر حفظ الباقة على الجهاز. حاول مرة أخرى.",
             "Paket cihaza kaydedilemedi. Tekrar deneyin.",
             "Tidak dapat menyimpan paket di perangkat. Coba lagi.",
             "Pakej tidak dapat disimpan pada peranti. Cuba lagi.")
    }
    var templateRemove: String {
        text("Удалить из сохранённых",
             "Remove from saved",
             "Saqlanganlardan o‘chirish",
             "Сақланганлардан ўчириш",
             "إزالة من المحفوظات",
             "Kayıtlılardan kaldır",
             "Hapus dari tersimpan",
             "Alih keluar daripada simpanan")
    }
    var templateDeleteNote: String {
        text("Удалится только Ваша копия. Поездка близкого останется без изменений.",
             "Only your saved copy will be removed. Your loved one’s trip stays unchanged.",
             "Faqat sizning nusxangiz o‘chadi. Yaqiningiz safari o‘zgarmaydi.",
             "Фақат сизнинг нусхангиз ўчади. Яқинингиз сафари ўзгармайди.",
             "تُحذف نسختك فقط وتبقى رحلة قريبك كما هي.",
             "Yalnızca kopyanız silinir. Yakınınızın seyahati değişmez.",
             "Hanya salinan Anda yang akan dihapus. Perjalanan asli tidak berubah.",
             "Hanya salinan anda akan dipadamkan. Perjalanan asal kekal.")
    }
    var templateCatalogue: String {
        text("Все пакеты",
             "All packages",
             "Barcha paketlar",
             "Барча пакетлар",
             "كل الباقات",
             "Tüm paketler",
             "Semua paket",
             "Semua pakej")
    }
    var templateDuration: String {
        text("Ночей",
             "Nights",
             "Tunlar",
             "Тунлар",
             "الليالي",
             "Gece",
             "Malam",
             "Malam")
    }
    var templateOriginal: String {
        text("В исходном пакете",
             "Original options",
             "Asl tarkibda",
             "Асл таркибда",
             "في الباقة الأصلية",
             "İlk pakette",
             "Opsi awal",
             "Pilihan asal")
    }
    var templateChanged: String {
        text("В новый расчёт не вошли",
             "Not in the new quote",
             "Yangi hisobga kiritilmadi",
             "Янги ҳисобга киритилмади",
             "لم تُدرج في السعر الجديد",
             "Yeni fiyata dahil değil",
             "Tidak termasuk dalam harga baru",
             "Tidak termasuk dalam harga baharu")
    }
    var templateReuseNote: String {
        text("Если при сохранении разрешён повтор, по этой копии можно будет собрать свою умру и после отзыва доступа.",
             "If planning is allowed when saved, the copy can still be used to plan a new Umrah after access ends.",
             "Saqlash paytida ruxsat bo‘lsa, kirish yopilgach ham nusxa asosida yangi umra rejalash mumkin.",
             "Сақлаш пайтида рухсат бўлса, кириш ёпилгач ҳам нусха асосида янги умра режалаш мумкин.",
             "إذا سُمح بالتخطيط وقت الحفظ، تبقى النسخة متاحة لتخطيط عمرة جديدة بعد انتهاء الوصول.",
             "Kaydederken izin verildiyse erişim sona erdikten sonra da bu kopyayla yeni bir umre planlanabilir.",
             "Jika diizinkan saat menyimpan, salinan ini tetap bisa dipakai untuk merencanakan umrah setelah akses berakhir.",
             "Jika dibenarkan semasa menyimpan, salinan ini masih boleh digunakan untuk merancang umrah selepas akses tamat.")
    }
}
