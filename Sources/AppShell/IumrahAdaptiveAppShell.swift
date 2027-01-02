import SwiftUI

/// Platform-adaptive app chrome.
///
/// iPhone / narrow iPad windows retain TabView inside NavigationOverlayKit.
/// Regular-width iPad and Mac switch to the system NavigationSplitView model so
/// the app behaves like a first-class large-screen application rather than a
/// stretched phone interface.
struct IumrahAdaptiveAppShell<CompactContent: View, DetailContent: View>: View {
    @Environment(\.iumrahAdaptiveLayout) private var layout
    @EnvironmentObject private var chrome: AppChromeStore

    private let compactContent: CompactContent
    private let detailContent: (AppTab) -> DetailContent

    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(
        @ViewBuilder compact: () -> CompactContent,
        @ViewBuilder detail: @escaping (AppTab) -> DetailContent
    ) {
        compactContent = compact()
        detailContent = detail
    }

    @ViewBuilder
    var body: some View {
        if layout.usesSidebarNavigation {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                IumrahLargeScreenSidebar()
                    .navigationSplitViewColumnWidth(min: 228, ideal: 268, max: 310)
            } detail: {
                // Re-resolve the layout from the actual detail-column width.
                // A 1024pt iPad window may only leave ~700pt for content once
                // the sidebar is visible; feature grids must react to that
                // real width rather than the outer scene width.
                IumrahAdaptiveLayoutHost {
                    detailContent(chrome.currentTab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.iumrahPageBackground.ignoresSafeArea())
                }
            }
            .navigationSplitViewStyle(.balanced)
            .environment(\.iumrahNavigationChromeStyle, .sidebar)
            .onAppear {
                columnVisibility = chrome.isImmersiveMode ? .detailOnly : .all
            }
            .onChange(of: chrome.isImmersiveMode) { _, immersive in
                withAnimation(.easeInOut(duration: 0.20)) {
                    columnVisibility = immersive ? .detailOnly : .all
                }
            }
        } else {
            SidebarDrawerHost {
                compactContent
            }
            .environment(\.iumrahNavigationChromeStyle, .drawer)
        }
    }
}

extension AppTab {
    var systemImage: String {
        switch self {
        case .home: return "house"
        case .hotels: return "shippingbox"
        case .together: return "person.2.fill"
        case .booking: return "suitcase"
        case .care: return "heart.fill"
        case .account: return "person.crop.circle"
        case .flights: return "airplane"
        case .documents: return "doc.on.doc"
        }
    }

    func title(for language: AppSettingsStore.Language) -> String {
        switch self {
        case .home:
            return L10n.text("tab_home", language)
        case .together:
            return IumrahNavigationCopy.text(language, "Близкие", "Loved ones", "Yaqinlar", "Яқинлар", "الأحباء", "Yakınlar", "Orang terdekat", "Orang tersayang")
        case .hotels:
            return IumrahNavigationCopy.text(language, "Пакеты", "Packages", "Paketlar", "Пакетлар", "الباقات", "Paketler", "Paket", "Pakej")
        case .booking:
            return IumrahNavigationCopy.trips(language)
        case .care:
            return L10n.text("tab_care", language)
        case .flights: return IumrahNavigationCopy.flights(language)
        case .documents: return IumrahNavigationCopy.documents(language)
        case .account:
            return IumrahNavigationCopy.text(language, "Аккаунт", "Account", "Hisob", "Ҳисоб", "الحساب", "Hesap", "Akun", "Akaun")
        }
    }
}

/// Navigation labels are localised independently of phase-specific page content.
enum IumrahNavigationCopy {
    static func text(_ l: AppSettingsStore.Language, _ ru: String, _ en: String, _ uz: String, _ cy: String, _ ar: String, _ tr: String, _ id: String, _ ms: String) -> String {
        switch l {
        case .russian: return ru
        case .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        case .arabic: return ar
        case .turkish: return tr
        case .indonesian: return id
        case .malay: return ms
        }
    }
    static func pastTrips(_ l: AppSettingsStore.Language) -> String {
        text(l, "Прошлые поездки", "Past trips", "O‘tgan safarlar", "Ўтган сафарлар",
             "الرحلات السابقة", "Geçmiş seyahatler", "Perjalanan sebelumnya", "Perjalanan lalu")
    }
    static func trips(_ l: AppSettingsStore.Language) -> String { text(l, "Поездки", "Trips", "Safarlar", "Сафарлар", "الرحلات", "Seyahatler", "Perjalanan", "Perjalanan") }
    static func close(_ l: AppSettingsStore.Language) -> String { text(l, "Закрыть", "Close", "Yopish", "Ёпиш", "إغلاق", "Kapat", "Tutup", "Tutup") }
    static func navigation(_ l: AppSettingsStore.Language) -> String { text(l, "Навигация", "Navigation", "Navigatsiya", "Навигация", "التنقل", "Gezinme", "Navigasi", "Navigasi") }
    static func services(_ l: AppSettingsStore.Language) -> String { text(l, "Сервисы", "Services", "Xizmatlar", "Хизматлар", "الخدمات", "Hizmetler", "Layanan", "Perkhidmatan") }
    static func personal(_ l: AppSettingsStore.Language) -> String { text(l, "Личное", "Personal", "Shaxsiy", "Шахсий", "شخصي", "Kişisel", "Pribadi", "Peribadi") }
    static func airport(_ l: AppSettingsStore.Language) -> String { text(l, "Табло аэропорта", "Airport board", "Aeroport tablosi", "Аэропорт таблоси", "لوحة المطار", "Havalimanı panosu", "Papan bandara", "Papan lapangan terbang") }
    static func family(_ l: AppSettingsStore.Language) -> String { text(l, "Близкие и локатор", "Family & location", "Yaqinlar va joylashuv", "Яқинлар ва жойлашув", "العائلة والموقع", "Aile ve konum", "Keluarga & lokasi", "Keluarga & lokasi") }
    static func guide(_ l: AppSettingsStore.Language) -> String { text(l, "Гид по умре", "Umrah guide", "Umra qo‘llanmasi", "Умра қўлланмаси", "دليل العمرة", "Umre rehberi", "Panduan umrah", "Panduan umrah") }
    static func prayer(_ l: AppSettingsStore.Language) -> String { text(l, "Время молитв", "Prayer times", "Namoz vaqtlari", "Намоз вақтлари", "مواقيت الصلاة", "Namaz vakitleri", "Waktu salat", "Waktu solat") }
    static func saved(_ l: AppSettingsStore.Language) -> String { text(l, "Сохранённое", "Saved", "Saqlanganlar", "Сақланганлар", "المحفوظات", "Kaydedilenler", "Tersimpan", "Disimpan") }
    static func notifications(_ l: AppSettingsStore.Language) -> String { text(l, "Уведомления", "Notifications", "Bildirishnomalar", "Билдиришномалар", "الإشعارات", "Bildirimler", "Notifikasi", "Pemberitahuan") }
    static func history(_ l: AppSettingsStore.Language) -> String { text(l, "История действий", "Activity history", "Harakatlar tarixi", "Ҳаракатлар тарихи", "سجل النشاط", "Etkinlik geçmişi", "Riwayat aktivitas", "Sejarah aktiviti") }
    static func recent(_ l: AppSettingsStore.Language) -> String { text(l, "Недавнее", "Recent", "So‘nggilar", "Сўнггилар", "الأخيرة", "Son kullanılanlar", "Terbaru", "Terkini") }
    static func smart(_ l: AppSettingsStore.Language) -> String { text(l, "Умный конфигуратор", "Smart trip builder", "Aqlli rejalashtirish", "Ақлли режалаштириш", "مخطط الرحلة الذكي", "Akıllı planlayıcı", "Perencana pintar", "Perancang pintar") }
    static func appearance(_ l: AppSettingsStore.Language) -> String { text(l, "Оформление", "Appearance", "Ko‘rinish", "Кўриниш", "المظهر", "Görünüm", "Tampilan", "Penampilan") }
    static func create(_ l: AppSettingsStore.Language) -> String { text(l, "Создать поездку", "Create a trip", "Safar yaratish", "Сафар яратиш", "إنشاء رحلة", "Seyahat oluştur", "Buat perjalanan", "Cipta perjalanan") }
    static func tripState(_ l: AppSettingsStore.Language) -> String { text(l, "Состояние поездки", "Trip status", "Safar holati", "Сафар ҳолати", "حالة الرحلة", "Seyahat durumu", "Status perjalanan", "Status perjalanan") }
    static func flights(_ l: AppSettingsStore.Language) -> String { text(l, "Рейсы", "Flights", "Reyslar", "Рейслар", "الرحلات الجوية", "Uçuşlar", "Penerbangan", "Penerbangan") }
    static func documents(_ l: AppSettingsStore.Language) -> String { text(l, "Документы", "Documents", "Hujjatlar", "Ҳужжатлар", "الوثائق", "Belgeler", "Dokumen", "Dokumen") }
    static func transfer(_ l: AppSettingsStore.Language) -> String { text(l, "Трансфер", "Transfer", "Transfer", "Трансфер", "النقل", "Transfer", "Transfer", "Transfer") }
    static func team(_ l: AppSettingsStore.Language) -> String { text(l, "Гиды и команда", "Guides & team", "Gidlar va jamoa", "Гидлар ва жамоа", "المرشدون والفريق", "Rehberler ve ekip", "Pemandu & tim", "Pemandu & pasukan") }
    static func myPackage(_ l: AppSettingsStore.Language) -> String { text(l, "Мой пакет", "My package", "Mening paketim", "Менинг пакетим", "باقتي", "Paketim", "Paket saya", "Pakej saya") }
    static func packages(_ l: AppSettingsStore.Language) -> String { text(l, "Готовые пакеты", "Ready packages", "Tayyor paketlar", "Тайёр пакетлар", "الباقات الجاهزة", "Hazır paketler", "Paket siap", "Pakej tersedia") }
    static func phase(_ l: AppSettingsStore.Language, _ phase: IumrahJourneyPhase) -> String {
        switch phase {
        case .discovery: return text(l, "До бронирования", "Before booking", "Bron qilishdan oldin", "Брон қилишдан олдин", "قبل الحجز", "Rezervasyon öncesi", "Sebelum pemesanan", "Sebelum tempahan")
        case .verification: return text(l, "Проверка наличия", "Checking availability", "Mavjudlik tekshirilmoqda", "Мавжудлик текширилмоқда", "التحقق من التوفر", "Müsaitlik kontrolü", "Memeriksa ketersediaan", "Menyemak ketersediaan")
        case .payment: return text(l, "Ожидание оплаты", "Awaiting payment", "To‘lov kutilmoqda", "Тўлов кутилмоқда", "بانتظار الدفع", "Ödeme bekleniyor", "Menunggu pembayaran", "Menunggu bayaran")
        case .preparation: return text(l, "Оплачено и подтверждено", "Paid and confirmed", "To‘langan va tasdiqlangan", "Тўланган ва тасдиқланган", "مدفوعة ومؤكدة", "Ödendi ve onaylandı", "Dibayar dan dikonfirmasi", "Dibayar dan disahkan")
        case .ready: return text(l, "Документы готовы", "Documents ready", "Hujjatlar tayyor", "Ҳужжатлар тайёр", "الوثائق جاهزة", "Belgeler hazır", "Dokumen siap", "Dokumen sedia")
        case .travel: return text(l, "В поездке", "Travelling", "Safarda", "Сафарда", "في الرحلة", "Seyahatte", "Dalam perjalanan", "Dalam perjalanan")
        case .completed: return text(l, "Завершено", "Completed", "Yakunlandi", "Якунланди", "مكتملة", "Tamamlandı", "Selesai", "Selesai")
        }
    }
    static func pinned(_ l: AppSettingsStore.Language) -> String { text(l, "Закреплённое", "Pinned", "Mahkamlangan", "Маҳкамланган", "المثبتة", "Sabitlenenler", "Disematkan", "Disemat") }
    static func bookings(_ l: AppSettingsStore.Language) -> String { text(l, "Мои бронирования", "My bookings", "Bronlarim", "Бронларим", "حجوزاتي", "Rezervasyonlarım", "Pemesanan saya", "Tempahan saya") }
    static func openTrip(_ l: AppSettingsStore.Language) -> String { text(l, "Открыть поездку", "Open trip", "Safarni ochish", "Сафарни очиш", "فتح الرحلة", "Seyahati aç", "Buka perjalanan", "Buka perjalanan") }
    static func checking(_ l: AppSettingsStore.Language) -> String { text(l, "Уточняем состояние", "Checking status", "Holat aniqlanmoqda", "Ҳолат аниқланмоқда", "التحقق من الحالة", "Durum kontrol ediliyor", "Memeriksa status", "Menyemak status") }
    static func currentTrip(_ l: AppSettingsStore.Language) -> String { text(l, "Текущая поездка", "Current trip", "Joriy safar", "Жорий сафар", "الرحلة الحالية", "Mevcut seyahat", "Perjalanan saat ini", "Perjalanan semasa") }
    static func group(_ l: AppSettingsStore.Language, _ group: IumrahSidebarGroup) -> String {
        switch group {
        case .phase(let value): return phase(l, value)
        case .unknown: return checking(l)
        case .inactive: return text(l, "Неактивные бронирования", "Inactive bookings", "Faol bo‘lmagan bronlar", "Фаол бўлмаган бронлар", "الحجوزات غير النشطة", "Etkin olmayan rezervasyonlar", "Pemesanan tidak aktif", "Tempahan tidak aktif")
        }
    }

}
