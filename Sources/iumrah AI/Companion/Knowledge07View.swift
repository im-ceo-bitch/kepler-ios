#if IUMRAH_AI_PILOT
import SwiftUI

private extension Knowledge07Topic {
    var symbol: String {
        switch self {
        case .prepare: return "checklist"
        case .documents: return "doc.on.doc"
        case .terms: return "list.bullet.rectangle"
        case .itinerary: return "calendar"
        case .transfer: return "car"
        case .support: return "bubble.left.and.bubble.right"
        case .rituals: return "book"
        case .visa: return "globe"
        }
    }
}

private struct Knowledge07Group: Identifiable {
    let title: String
    let articles: [Knowledge07Article]
    var id: String { title }
}

/// The caller provides the native navigation stack. Search is strictly in memory.
@MainActor
struct Knowledge07View: View {
    let language: AppSettingsStore.Language
    @Environment(\.dynamicTypeSize) private var type
    @State private var query = ""

    private var copy: Knowledge07Copy { .init(language: language) }
    private var groups: [Knowledge07Group] {
        let locale = Locale(identifier: language.localeIdentifier)
        let sections: [(String, [Knowledge07Topic])] = [
            (copy.before, [.prepare, .documents, .terms]),
            (copy.during, [.itinerary, .transfer, .support]),
            (copy.official, [.rituals, .visa])
        ]
        return sections.compactMap { title, topics in
            let articles = topics.map { copy.article($0) }.filter { $0.matches(query, locale: locale) }
            return articles.isEmpty ? nil : Knowledge07Group(title: title, articles: articles)
        }
    }

    var body: some View {
        let sections = groups
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if sections.isEmpty {
                    ContentUnavailableView(copy.empty, systemImage: "magnifyingglass")
                } else {
                    ForEach(sections) { group in
                        section(group)
                    }
                    Label(copy.offline, systemImage: "checkmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 14).padding(.bottom, 36)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.iumrahPageBackground)
        .navigationTitle(copy.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: copy.search)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
        .privacySensitive()
    }

    private func section(_ group: Knowledge07Group) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(group.title)
                .font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(group.articles) { item in
                    if item.id != group.articles.first?.id {
                        Divider().padding(.leading, type.isAccessibilitySize ? 0 : 40)
                    }
                    NavigationLink {
                        Knowledge07Detail(language: language, topic: item.topic)
                    } label: {
                        HStack(spacing: 12) {
                            if !type.isAccessibilitySize {
                                Image(systemName: item.topic.symbol)
                                    .font(.body.weight(.medium))
                                    .frame(width: 28)
                                    .accessibilityHidden(true)
                            }
                            Text(item.title)
                                .font(.body.weight(.medium))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 12)
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("iumrah.ai.guide." + item.id)
                }
            }
            .padding(.horizontal, IumrahFoundation.Space.cardInset)
            .padding(.vertical, 4)
            .iumrahLiveInformationCard(padding: 0, surface: .iumrahRaisedBackground)
        }
    }
}

/// Direct access from a contextual tip shows the same dated article as the index.
/// Links are explicit gestures. No page embeds, URL previews or remote images.
@MainActor
struct Knowledge07Detail: View {
    let language: AppSettingsStore.Language
    let topic: Knowledge07Topic
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    private var copy: Knowledge07Copy { .init(language: language) }

    var body: some View {
        let item = copy.article(topic)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: topic.symbol)
                    .font(.title.weight(.medium))
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: item.first)
                    Text(verbatim: item.next)
                }
                .font(.body).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                Divider()
                if let origin = item.origin {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(copy.basis).font(.footnote).foregroundStyle(.secondary)
                        Text(verbatim: "iumrah · " + origin).font(.subheadline.weight(.medium))
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(copy.official).font(.headline).accessibilityAddTraits(.isHeader)
                        ForEach(item.sites) { site in
                            if let url = site.destination(arabic: language.isRightToLeft) {
                                reference(site, url)
                            }
                        }
                        Text(copy.web).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Text(verbatim: copy.edition + " " + Knowledge07Copy.version + " · " + copy.editionDate)
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("iumrah.ai.guide.edition")
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 22).padding(.bottom, 36)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.iumrahPageBackground)
        .navigationTitle(copy.title)
        .navigationBarTitleDisplayMode(.inline)
        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private func reference(_ site: Knowledge07Site, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy.label(site)).font(.body.weight(.semibold))
                    Text(verbatim: url.host ?? "").font(.footnote).foregroundStyle(.secondary)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.forward").font(.headline).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .iumrahLiveInformationCard(padding: 16, surface: .iumrahRaisedBackground)
        }
        .buttonStyle(.plain)
        .disabled(network.status == .offline)
        .accessibilityIdentifier("iumrah.ai.guide.link." + site.id)
    }
}
#endif
