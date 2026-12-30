import SwiftUI

/// An icon that can emerge from a rotating orbit dot. All artwork is native SF Symbols.
struct IumrahOrbitService: Identifiable, Hashable {
    let id: String
    let symbol: String
}

extension IumrahOrbitService {
    /// Only include services selected in the real JourneyStore. This is a visual
    /// summary, not a booking/quote confirmation or an inventory guarantee.
    @MainActor
    static func selectedForJourney(_ journey: JourneyStore) -> [IumrahOrbitService] {
        var result: [IumrahOrbitService] = []
        if journey.selectedOutbound != nil || journey.selectedInbound != nil ||
            !journey.localJourneyFlights.isEmpty || !journey.stagedUmrahFlights.isEmpty {
            result.append(.init(id: "flight", symbol: "airplane"))
        }
        if journey.selectedHotel != nil || journey.selectedMadinahHotel != nil ||
            !journey.localJourneyRooms.isEmpty {
            result.append(.init(id: "hotel", symbol: "building.2.fill"))
        }
        if journey.transferSelectionConfirmed {
            result.append(.init(id: "transfer", symbol: "car.side.fill"))
        }
        if journey.haramainTrainSelected {
            result.append(.init(id: "train", symbol: "tram.fill"))
        }
        return result
    }
}

