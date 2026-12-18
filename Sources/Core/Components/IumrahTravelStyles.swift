import SwiftUI

/// Presentation-only roles for a real stored journey. Never infer a booking,
/// publication, payment or identity state from visual progress.
struct IumrahTravelStatusLabel: View {
    let status: String
    let language: AppSettingsStore.Language

    var body: some View {
        Label {
            Text(L10n.status(status, language)).font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: IumrahBookingStatusVisual.symbol(for: status))
                .foregroundStyle(IumrahBookingStatusVisual.color(for: status))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, IumrahFoundation.Space.sm)
        .padding(.vertical, IumrahFoundation.Space.xs)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: IumrahFoundation.Radius.control, style: .continuous))
    }
}

/// A key/value pair can grow vertically without compressing private document
/// references, room names or monetary values.
struct IumrahTravelFact: View {
    let title: String
    let value: String
    var symbol: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) :
            AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: IumrahFoundation.Space.sm))
        layout {
            HStack(spacing: IumrahFoundation.Space.xxs) {
                if let symbol { Image(systemName: symbol).foregroundStyle(.secondary).accessibilityHidden(true) }
                Text(title).font(IumrahType.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(value).font(IumrahType.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A read or navigation row; the caller supplies the actual Button/NavigationLink.
struct IumrahTravelRow: View {
    let title: String
    var subtitle: String? = nil
    let symbol: String
    var tint: Color = .primary
    var navigates = true

    var body: some View {
        HStack(alignment: .center, spacing: IumrahFoundation.Space.sm) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: IumrahFoundation.Size.minimumTapTarget, height: IumrahFoundation.Size.minimumTapTarget)
                .background(Color.iumrahRaisedBackground, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                Text(title).font(IumrahType.cardTitle).fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(IumrahType.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if navigates {
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: IumrahFoundation.Size.minimumTapTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One card for the active-trip switcher and history; no fake fare or status.
struct IumrahStoredTripSummaryCard: View {
    let session: StoredBookingSession
    let language: AppSettingsStore.Language

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                    Text("\(session.booking.route.originCode) → \(session.booking.route.outboundDestination)")
                        .font(IumrahType.sectionTitle).fixedSize(horizontal: false, vertical: true)
                    Text("\(L10n.date(session.booking.input.startDate, language)) — \(L10n.date(session.booking.input.endDate, language))")
                        .font(IumrahType.secondary).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(session.displayBookingNumber).font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
            IumrahTravelStatusLabel(status: session.effectiveStatus, language: language)
            if let total = IumrahBookingExperiencePolicy.validMoney(session.booking.totalUsd), total > 0 {
                IumrahTravelFact(title: IumrahFlightCopy.text(language, "Стоимость пакета", "Package total", "Paket narxi", "Пакет нархи"),
                    value: total.formatted(.currency(code: "USD").locale(Locale(identifier: language.localeIdentifier))))
            }
        }
        .foregroundStyle(Color.primary)
        .iumrahLiveInformationCard()
        .accessibilityElement(children: .combine)
    }
}

/// Real passport readiness, no simulated progress when the list is unavailable.
struct IumrahTravelDocumentProgress: View {
    let title: String
    let attached: Int
    let expected: Int
    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(IumrahType.cardTitle).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(expected > 0 ? "\(attached) / \(expected)" : "—")
                    .font(.headline.monospacedDigit())
            }
            if expected > 0 {
                ProgressView(value: Double(min(max(0, attached), expected)), total: Double(expected))
                    .tint(Color.primary)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
