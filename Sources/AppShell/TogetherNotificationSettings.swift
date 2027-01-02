import SwiftUI
import UIKit
import UserNotifications

struct TogetherAlertCopy {
    let language: AppSettingsStore.Language
    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String,
                   _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(language, ru, en, uz, cy, ar, tr, id, ms)
    }

    var title: String {
        t("Уведомления от близких", "Family notifications", "Yaqinlardan bildirishnomalar",
          "Яқинлардан билдиришномалар", "إشعارات العائلة", "Yakınlardan bildirimler",
          "Notifikasi keluarga", "Pemberitahuan keluarga")
    }
    var hint: String {
        t("Запросы на поиск и звук, просьбы о помощи и изменения места встречи во всех Ваших поездках.",
          "Search and sound requests, calls for help and meeting point changes across your trips.",
          "Barcha safarlarda qidiruv va ovoz so‘rovlari, yordam chaqiruvlari va uchrashuv joyi o‘zgarishlari.",
          "Барча сафарларда қидирув ва овоз сўровлари, ёрдам чақирувлари ва учрашув жойи ўзгаришлари.",
          "طلبات البحث والصوت والمساعدة وتغييرات نقطة اللقاء في جميع رحلاتك.",
          "Tüm seyahatlerinizde arama, ses ve yardım istekleri ile buluşma yeri değişiklikleri.",
          "Permintaan pencarian, suara dan bantuan serta perubahan titik temu di semua perjalanan.",
          "Permintaan carian, bunyi dan bantuan serta perubahan tempat pertemuan dalam semua perjalanan.")
    }
    var settings: String {
        t("Разрешить в Настройках", "Allow in Settings", "Sozlamalarda ruxsat berish",
          "Созламаларда рухсат бериш", "السماح في الإعدادات", "Ayarlarda izin ver",
          "Izinkan di Pengaturan", "Benarkan dalam Tetapan")
    }
    var pending: String {
        t("Ждём подтверждения", "Waiting for confirmation", "Tasdiq kutilmoqda", "Тасдиқ кутилмоқда",
          "بانتظار التأكيد", "Onay bekleniyor", "Menunggu konfirmasi", "Menunggu pengesahan")
    }
    var retry: String {
        t("Повторить синхронизацию", "Retry sync", "Qayta sinxronlash", "Қайта синхронлаш",
          "إعادة المزامنة", "Yeniden eşzamanla", "Sinkronkan lagi", "Segerakkan semula")
    }
    var expired: String {
        t("Это обновление уже недоступно", "This update is no longer available",
          "Bu yangilik endi mavjud emas", "Бу янгилик энди мавжуд эмас", "لم يعد هذا التحديث متاحًا",
          "Bu güncelleme artık kullanılamıyor", "Pembaruan ini sudah tidak tersedia", "Kemas kini ini tidak lagi tersedia")
    }
}

struct TogetherNotificationSettings: View {
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.openURL) private var openURL
    @ObservedObject private var alerts = TogetherAlerts.shared
    @ObservedObject private var push = PushNotificationManager.shared
    private var copy: TogetherAlertCopy { .init(language: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            Toggle(isOn: Binding(get: { alerts.enabled }, set: { alerts.change($0, for: together) })) {
                Text(copy.title).font(IumrahType.cardTitle).fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 44)
            .disabled(!alerts.enabled && (together.room == nil || push.authorizationStatus == .denied))
            .accessibilityIdentifier("together.notifications")
            .accessibilityHint(Text(copy.hint))
            Text(copy.hint).font(IumrahType.secondary).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if push.authorizationStatus == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Button(copy.settings) { openURL(url) }.frame(minHeight: 44)
            } else if alerts.status == .pending {
                Label(copy.pending, systemImage: "clock").font(.footnote).foregroundStyle(.secondary)
            } else if alerts.status == .failure {
                Button(copy.retry) { alerts.change(alerts.enabled, for: together) }.frame(minHeight: 44)
            }
        }.iumrahCard()
    }
}
