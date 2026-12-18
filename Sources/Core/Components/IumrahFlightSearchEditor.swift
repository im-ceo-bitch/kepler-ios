import SwiftUI

/// Edits a copy: opening or dismissing the card never invalidates a selection.
struct IumrahFlightSearchEditor: View {
    @EnvironmentObject private var journey: JourneyStore
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var draft = TripDraft()
    var lockParty = false
    var onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahDiscoveryLayout.formSpacing) {
            AirportSelectorButton(airport: $draft.originAirport, fallbackCode: $draft.origin, cornerRadius: IumrahFoundation.Radius.control, monochrome: true, compact: true).iumrahDiscoveryFormRow()
            DatePicker(IumrahFlightCopy.text(settings.language, "Вылет", "Departure", "Ketish", "Кетиш"), selection: $draft.departureDate, in: Date()..., displayedComponents: .date).iumrahDiscoveryFormRow()
            DatePicker(IumrahFlightCopy.text(settings.language, "Обратно", "Return", "Qaytish", "Қайтиш"), selection: $draft.returnDate, in: draft.departureDate..., displayedComponents: .date).iumrahDiscoveryFormRow()
            if !lockParty {
            Stepper(IumrahFlightCopy.text(settings.language, "Взрослые", "Adults", "Kattalar", "Катталар") + ": \(draft.adults)", value: $draft.adults, in: 1...9).iumrahDiscoveryFormRow()
            Stepper(IumrahFlightCopy.text(settings.language, "Дети", "Children", "Bolalar", "Болалар") + ": \(draft.children)", value: $draft.children, in: 0...8).iumrahDiscoveryFormRow()
            Stepper(IumrahFlightCopy.text(settings.language, "Младенцы", "Infants", "Chaqaloqlar", "Чақалоқлар") + ": \(draft.infants)", value: $draft.infants, in: 0...draft.adults).iumrahDiscoveryFormRow()
            }
            Picker(IumrahFlightCopy.text(settings.language, "Класс", "Cabin", "Klass", "Класс"), selection: Binding(get: { draft.effectiveFlightFilters.cabinClass }, set: {
                var filters = draft.effectiveFlightFilters
                filters.cabinClass = $0
                draft.flightFilters = filters
            })) {
                Text(IumrahFlightCopy.text(settings.language, "Эконом", "Economy", "Ekonom", "Эконом")).tag(FlightCabinClass.economy)
                Text(IumrahFlightCopy.text(settings.language, "Премиум-эконом", "Premium economy", "Premium ekonom", "Премиум эконом")).tag(FlightCabinClass.premiumEconomy)
                Text(IumrahFlightCopy.text(settings.language, "Бизнес", "Business", "Biznes", "Бизнес")).tag(FlightCabinClass.business)
                Text(IumrahFlightCopy.text(settings.language, "Первый", "First", "Birinchi", "Биринчи")).tag(FlightCabinClass.first)
            }.pickerStyle(.menu).tint(.primary).iumrahDiscoveryFormRow()
            Button(IumrahFlightCopy.text(settings.language, "Обновить поиск", "Update search", "Qidiruvni yangilash", "Қидирувни янгилаш")) {
                journey.resetAfterTripChange()
                journey.clearStagedUmrahFlights()
                draft.saudiArrivalDate = nil
                journey.trip = draft
                onApply()
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(draft.returnDate <= draft.departureDate || draft.travelerCount > 9)
        }
        .font(.subheadline)
        .onAppear { draft = journey.trip }
    }
}
