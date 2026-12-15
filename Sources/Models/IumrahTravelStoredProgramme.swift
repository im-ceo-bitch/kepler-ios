import Foundation

struct IumrahTravelStoredProgramme: Codable {
    let items: [BookingItineraryItem]
    let observedAt: Date
}
extension BookingItineraryItem {
    var travelEvent: IumrahTravelEvent { .init(id: id, day: dateLocal, time: timeLocal, kind: kind, state: executionState, location: location, order: sortOrder) }
}
