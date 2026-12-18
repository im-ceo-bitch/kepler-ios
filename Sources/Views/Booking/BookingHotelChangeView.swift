import SwiftUI

struct BookingHotelChangeView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.dismiss) private var dismiss

    let bookingID: String
    let role: HotelSelectionRole

    @State private var hotels: [HotelSummary] = []
    @State private var isLoading = false
    @State private var didLoad = false
    @State private var errorMessage: String?

    private let service = HotelCatalogService()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.text("booking_change_hotel_body", settings.language))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if isLoading && hotels.isEmpty {
                        IumrahDiscoveryStatus(kind: .loading, title: IumrahFlightCopy.text(settings.language, "Загружаем отели", "Loading hotels", "Mehmonxonalar yuklanmoqda", "Меҳмонхоналар юкланмоқда"))
                    } else if didLoad && hotels.isEmpty && errorMessage == nil {
                        IumrahDiscoveryStatus(kind: .empty, title: IumrahFlightCopy.text(settings.language, "Нет доступных отелей", "No hotels available", "Mehmonxonalar mavjud emas", "Меҳмонхоналар мавжуд эмас"), symbol: "building.2", actionTitle: L10n.text("retry", settings.language), action: { Task { await load() } })
                    }

                    ForEach(hotels) { hotel in
                        NavigationLink {
                            HotelDetailView(
                                hotel: hotel,
                                bookingID: bookingID,
                                selectionRole: role,
                                onSelectionSaved: {
                                    dismiss()
                                }
                            )
                        } label: {
                            HotelCard(hotel: hotel)
                        }
                        .buttonStyle(.plain)
                    }

                    if let errorMessage {
                        IumrahDiscoveryStatus(kind: .failed, title: L10n.text("hotels_load_error", settings.language), detail: errorMessage,
                            symbol: "exclamationmark.triangle", actionTitle: L10n.text("retry", settings.language), action: { Task { await load() } })
                    }
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.top, 18)
                .padding(.bottom, 46)
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(L10n.text("booking_change_hotel_title", settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark").accessibilityLabel(L10n.text("cancel", settings.language))
                    }
                }
            }
            .task { await load() }
        }
    }

    @MainActor
    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            hotels = try await service.listHotels(city: role == .madinah ? "Madinah" : "Makkah")
            didLoad = true
        } catch {
            errorMessage = L10n.text("hotels_load_error", settings.language)
        }
    }
}
