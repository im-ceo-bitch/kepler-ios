import SwiftUI

/// One height for all three roles. Action pairs use a single row only
/// when both labels fit. Each scroll target exists exactly once.
struct CareEqualLayout: Layout {
    var inlineWhenPossible = false

    private var gap: CGFloat {
        inlineWhenPossible ? IumrahFoundation.Space.xs : IumrahFoundation.Space.sm
    }

    private func metrics(_ proposedWidth: CGFloat?, _ views: Subviews) -> (width: CGFloat, height: CGFloat, inline: Bool) {
        let width = proposedWidth.flatMap { $0.isFinite ? max(0, $0) : nil }
        let ideal = (inlineWhenPossible || width == nil)
            ? views.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0 : 0
        let count = CGFloat(views.count)
        let gaps = gap * (count - 1)
        let available = width ?? (inlineWhenPossible ? ideal * count + gaps : ideal)
        let inline = inlineWhenPossible && ideal * count + gaps <= available
        let cell = inline ? (available - gaps) / count : available
        let size = ProposedViewSize(width: cell, height: nil)
        let height = views.map { $0.sizeThatFits(size).height }.max() ?? 0
        return (available, inline ? height : count * height + gaps, inline)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let result = metrics(proposal.width, subviews)
        return CGSize(width: result.width, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let inline = inlineWhenPossible && metrics(bounds.width, subviews).inline
        let count = CGFloat(subviews.count)
        let gaps = gap * (count - 1)
        let width = inline ? max(0, (bounds.width - gaps) / count) : bounds.width
        let height = inline ? bounds.height : max(0, (bounds.height - gaps) / count)
        for (index, child) in subviews.enumerated() {
            let x = bounds.minX + (inline ? CGFloat(index) * (width + gap) : 0)
            let y = bounds.minY + (inline ? 0 : CGFloat(index) * (height + gap))
            child.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .init(width: width, height: height))
        }
    }
}

struct CareHighlight: ViewModifier {
    let active: Bool
    var pill = false

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: pill ? 1000 : IumrahDesign.cardRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(active ? 0.42 : 0), lineWidth: 1.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct CareTeamCard: View {
    let role: CareTarget
    let session: StoredBookingSession
    let copy: CareCopy
    let open: (URL) -> Void
    let chatAvailable: Bool
    let ask: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var contact: CareTeamContact {
        let phase = session.journeyCandidate.status.phase
        if role == .guide {
            let guide = session.guide
            return CareTeamContact(phase: phase, name: guide?.displayName, phone: guide?.phoneSA, alternate: guide?.phoneUZ,
                                   telegram: guide?.telegram, whatsApp: guide?.whatsapp)
        }
        let assignment = role == .driver ? session.driver : session.agency
        return CareTeamContact(phase: phase, name: assignment?.displayName, phone: assignment?.phone,
                               telegram: assignment?.telegram, whatsApp: assignment?.whatsapp)
    }

    private func profile(for contact: CareTeamContact) -> IumrahPublicProfile? {
        guard role == .guide, contact.canContact, let id = session.guide?.id, !id.isEmpty else { return nil }
        return IumrahHomeTeamDirectory.shared.publicProfiles.first {
            $0.id == id && !$0.isOwner && $0.roleKind.lowercased() == "guide"
        }
    }

    var body: some View {
        let value = contact
        let guide = profile(for: value)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: IumrahFoundation.Space.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: IumrahFoundation.Space.md))
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            layout {
                if let guide {
                    IumrahTeamAvatar(member: guide, size: 56)
                } else {
                    Image(systemName: role.symbol)
                        .font(.title2.weight(.medium)).frame(width: 56, height: 56)
                        .background(Color.iumrahRaisedBackground, in: Circle())
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    Text(value.canContact ? copy.role(role) : copy.label(role))
                        .font(IumrahType.cardTitle).accessibilityAddTraits(.isHeader)
                    if let name = value.name { Text(verbatim: name).font(.body.weight(.medium)) }
                    if let languages = guide?.languages, !languages.isEmpty {
                        Text(verbatim: languages.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let phone = value.phone {
                        Text(verbatim: String(phone.absoluteString.dropFirst(4)))
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            .environment(\.layoutDirection, .leftToRight)
                            .textSelection(.enabled)
                    } else if !value.canContact || value.name == nil {
                        Text(copy.purpose(role)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if value.canContact {
                CareEqualLayout(inlineWhenPossible: true) {
                    if let phone = value.phone {
                        action(copy.label(.phone), "phone", phone)
                    }
                    if let telegram = value.telegram, let whatsapp = value.whatsApp {
                        Menu {
                            Button("Telegram") { open(telegram) }
                            Button("WhatsApp") { open(whatsapp) }
                        } label: {
                            Label(copy.message, systemImage: "message")
                        }
                        .menuStyle(.button)
                        .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
                    } else if let address = value.telegram ?? value.whatsApp {
                        action(value.telegram == nil ? "WhatsApp" : "Telegram", "message", address)
                    }
                }
            } else {
                Button(action: ask) {
                    Label(chatAvailable ? copy.ask : copy.callCare, systemImage: chatAvailable ? "message" : "phone")
                }
                .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
            }
        }
        .iumrahCard()
        .accessibilityIdentifier("iumrah.care.team." + role.rawValue)
    }

    private func action(_ title: String, _ symbol: String, _ url: URL) -> some View {
        Button { open(url) } label: { Label(title, systemImage: symbol) }
            .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
    }
}

struct CareEmergencyCard: View {
    let copy: CareCopy
    let open: (URL) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            IumrahFoundationSectionTitle(title: copy.label(.emergency), subtitle: copy.country)
                .padding(.bottom, IumrahFoundation.Space.sm)
            ForEach(SaudiCareService.allCases) { service in
                if service != .unified { Divider() }
                Button {
                    if let url = service.callURL { open(url) }
                } label: {
                    serviceLabel(service)
                        .padding(.vertical, IumrahFoundation.Space.sm)
                        .frame(maxWidth: .infinity, minHeight: IumrahFoundation.Size.buttonHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel([copy.label(.phone), copy.service(service), service.rawValue,
                                     service == .unified ? copy.regions : "", copy.country].filter { !$0.isEmpty }.joined(separator: ", "))
                .accessibilityIdentifier("iumrah.care.saudi." + service.rawValue)
            }
        }
        .iumrahCard()
        .accessibilityIdentifier("iumrah.care.emergency")
    }

    private func serviceLabel(_ service: SaudiCareService) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            Image(systemName: service.symbol)
                .font(.title3.weight(.medium)).frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(copy.service(service)).font(.body.weight(.semibold))
                if service == .unified {
                    Text(copy.regions).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            Label(service.rawValue, systemImage: "phone.fill")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Color(uiColor: .systemRed))
                .fixedSize(horizontal: true, vertical: false)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

struct CareHelpCard: View {
    let copy: CareCopy
    let session: StoredBookingSession?
    let openFamily: () -> Void
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahObserverNavigation) private var observer

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            IumrahFoundationSectionTitle(title: copy.label(.help))
            if let session {
                answer(copy.documentQuestion, copy.documentAnswer) {
                    Button(copy.documents) { chrome.openJourneyContext(.documents, bookingID: session.id) }
                }
                Divider()
                answer(copy.flightQuestion, copy.flightAnswer) {
                    Button(copy.flights) { chrome.openJourneyContext(.flights, bookingID: session.id) }
                }
                Divider()
            } else if !observer {
                answer(copy.bookingQuestion, copy.bookingAnswer) {
                    Button(IumrahNavigationCopy.trips(copy.language)) { chrome.navigate(to: .booking) }
                }
                Divider()
            }
            answer(copy.changesQuestion, copy.changesAnswer) { EmptyView() }
            if session?.journeyCandidate.status.phase == .travel, IumrahClientReleasePolicy.familyEnabled {
                Divider()
                Button(action: openFamily) {
                    Label(IumrahNavigationCopy.family(copy.language), systemImage: "person.2")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }
        .iumrahCard()
    }

    private func answer<Action: View>(_ title: String, _ detail: String, @ViewBuilder action: () -> Action) -> some View {
        let actionView = action()
        return DisclosureGroup {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                actionView.buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, IumrahFoundation.Space.xs)
        } label: {
            Text(title).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }
}
