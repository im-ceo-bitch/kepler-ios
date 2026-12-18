import SwiftUI

/// Shared account/settings hierarchy. Rows use the same icon and type scale
/// as travel details; the owner retains its navigation and authorization.
struct IumrahAccountGroup<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            IumrahFoundationSectionTitle(title: title)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, IumrahFoundation.Space.md)
                .padding(.vertical, IumrahFoundation.Space.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.iumrahCardBackground,
                            in: RoundedRectangle(cornerRadius: IumrahFoundation.Radius.card, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct IumrahAccountDivider: View {
    var body: some View { Divider().padding(.leading, 56).accessibilityHidden(true) }
}

struct IumrahAccountRow: View {
    let symbol: String
    let title: String
    var detail: String? = nil
    var tint: Color = .primary
    var navigates = true

    var body: some View {
        IumrahTravelRow(title: title, subtitle: detail, symbol: symbol, tint: tint, navigates: navigates)
            .padding(.vertical, IumrahFoundation.Space.xs)
    }
}

/// A read-only fact is not a button or an editable field.
struct IumrahAccountReadOnlyRow: View {
    let symbol: String
    let title: String
    let value: String

    var body: some View {
        IumrahAccountRow(symbol: symbol, title: title, detail: value, navigates: false)
            .textSelection(.enabled)
    }
}
