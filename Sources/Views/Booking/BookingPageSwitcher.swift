import SwiftUI

enum BookingPrimaryPage: Hashable {
    case booking
    case status
    case schedule
}

struct BookingPageSwitcher: View {
    @EnvironmentObject private var settings: AppSettingsStore

    let selection: BookingPrimaryPage
    let onBooking: () -> Void
    let onStatus: () -> Void
    var onSchedule: () -> Void = {}

    var body: some View {
        IumrahGlassPillSelector<BookingPrimaryPage>(
            options: [
                .init(.booking, localized("Пакет", "Package", "Paket", "Пакет")),
                .init(.status, localized("Документы", "Documents", "Hujjatlar", "Ҳужжатлар")),
                .init(.schedule, localized("Расписание", "Schedule", "Jadval", "Жадвал"))
            ],
            selection: selection,
            onSelect: { newValue in
                guard newValue != selection else { return }
                switch newValue {
                case .booking: onBooking()
                case .status: onStatus()
                case .schedule: onSchedule()
                }
            }
        )
        .accessibilityLabel(localized("Раздел бронирования", "Booking section", "Bron bo‘limi", "Брон бўлими"))
    }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}
