import SwiftUI

/// A single standalone trip context: switching to package or documents does
/// not push another copy of the same booking onto the navigation stack.
struct BookingScheduleView: View {
    let bookingID: String

    var body: some View {
        BookingDetailView(bookingID: bookingID, initialPage: .schedule)
    }
}
