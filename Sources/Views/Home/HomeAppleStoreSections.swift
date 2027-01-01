import SwiftUI

struct IumrahHomeSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String = "square.grid.2x2"

    var body: some View {
        IumrahFoundationSectionTitle(title: title, subtitle: subtitle)
    }
}
