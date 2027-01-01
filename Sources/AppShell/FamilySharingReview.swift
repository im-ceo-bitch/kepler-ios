import SwiftUI

private extension FamilyGrant {
    var needsScheduleConsent: Bool {
        !rights.isDisjoint(with: [.nextEvents, .pastEvents]) &&
            (!rights.contains(.route) || rights.isDisjoint(with: [.flights, .hotels, .transfers]))
    }
}

/// Deliberately accepts only the grant. The sender's private nickname, booking
/// and comparison code cannot accidentally appear in a recipient's preview.
struct FamilySharingReview: View {
    let access: FamilyGrant
    var recipient = false
    var paused = false
    @EnvironmentObject private var settings: AppSettingsStore

    private var copy: FamilySharingCopy { .init(language: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(paused ? copy.permissions : (recipient ? copy.shared : copy.review))
                .font(IumrahType.cardTitle).accessibilityAddTraits(.isHeader)
            if paused {
                Label(copy.paused, systemImage: "pause.circle")
            }
            ForEach(FamilySharingGroup.allCases, id: \.self) { group in
                let selected = group.rights.filter { access.rights.contains($0) }
                if !selected.isEmpty {
                    Divider()
                    HStack(alignment: .firstTextBaseline, spacing: IumrahFoundation.Space.sm) {
                        Image(systemName: group.symbol).frame(width: 22).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                            Text(group.title(settings.language)).font(.headline)
                            if group == .position && access.locationPaused {
                                Text(copy.locationPaused).font(IumrahType.secondary.weight(.medium))
                            }
                            Text(selected.map { $0.title(settings.language) }.joined(separator: " · "))
                                .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                Text(copy.duration).font(.headline)
                Text(access.duration.title(settings.language))
                Text(copy.periodHint).foregroundStyle(Color.iumrahMuted)
            }
            .accessibilityElement(children: .combine)
            .font(IumrahType.secondary)
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                Text(copy.privacy)
                if access.rights.contains(.sharedTrip) { Text(copy.jointConsent) }
                if access.needsScheduleConsent { Text(copy.scheduleHint) }
                if access.rights.contains(.breakdown) { Text(copy.amountHint) }
                if access.rights.contains(.location) && !recipient { Text(copy.locationHint) }
                if access.rights.contains(.history) { Text(copy.historyHint) }
                if !recipient, access.allows(.call) || access.allows(.message) { Text(copy.phoneHint) }
                if access.rights.contains(.saveTemplate) {
                    Text(copy.templateHint)
                    if access.allows(.repeatTrip) {
                        Text(FamilyObserverCopy(language: settings.language).templateReuseNote)
                    }
                }
            }
            .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .iumrahCard()
    }
}

/// Each switch changes only the current draft. The server sees one atomic
/// update, and only after the sender has reviewed the resulting permissions.
struct FamilySharingEditor: View {
    @Binding var access: FamilyGrant
    let personalOnly: Bool
    private var groups: [FamilySharingGroup] {
        personalOnly ? [.position, .contact] : FamilySharingGroup.allCases
    }
    private func entries(_ group: FamilySharingGroup) -> [FamilyRight] {
        if personalOnly && group == .contact { return group.rights + [.sharedTrip, .notifications] }
        return group.rights
    }
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open: Set<FamilySharingGroup> = [.journey]
    private var copy: FamilySharingCopy { .init(language: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            VStack(spacing: 0) {
                ForEach(groups, id: \.self) { group in
                    if group != groups.first { Divider() }
                    section(group)
                }
            }
            .padding(.horizontal, IumrahDesign.cardPadding)
            .padding(.vertical, IumrahFoundation.Space.xs)
            .iumrahSurface()

            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                Text(copy.duration).font(IumrahType.cardTitle).accessibilityAddTraits(.isHeader)
                ForEach(FamilyDuration.allCases, id: \.self) { period in
                    let chosen = access.duration == period
                    Button {
                        guard !chosen else { return }
                        access.duration = period
                        IumrahHaptics.selection()
                    } label: {
                        HStack(spacing: IumrahFoundation.Space.sm) {
                            Text(period.title(settings.language)).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(chosen ? Color.iumrahSecurityBlue : Color.iumrahMuted)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("family.duration." + period.rawValue)
                }
                Text(copy.periodHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
            }.iumrahCard()
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { if personalOnly { open = [.position, .contact] } }
    }

    private func section(_ group: FamilySharingGroup) -> some View {
        let count = entries(group).filter { access.rights.contains($0) }.count
        let expanded = Binding<Bool>(get: { open.contains(group) }, set: { value in
            withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.change) {
                if value { open.insert(group) } else { open.remove(group) }
            }
        })
        return DisclosureGroup(isExpanded: expanded) {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                if group == .position {
                    Text(copy.locationHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                }
                ForEach(entries(group), id: \.self) { right in
                    row(right, in: group)
                }
                if group == .contact, access.allows(.call) || access.allows(.message) {
                    Text(copy.phoneHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                }
                if entries(group).contains(.sharedTrip) && access.rights.contains(.sharedTrip) {
                    Text(copy.jointConsent).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                }
                if group == .journey && access.needsScheduleConsent {
                    Text(copy.scheduleHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                }
                if group == .costs && access.rights.contains(.breakdown) {
                    Text(copy.amountHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                }
                if group == .package && access.rights.contains(.saveTemplate) {
                    Text(copy.templateHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    if access.allows(.repeatTrip) {
                        Text(FamilyObserverCopy(language: settings.language).templateReuseNote)
                            .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    }
                }
            }
            .padding(.bottom, IumrahFoundation.Space.sm)
        } label: {
            HStack(spacing: IumrahFoundation.Space.sm) {
                Image(systemName: group.symbol).frame(width: 22).accessibilityHidden(true)
                Text(group.title(settings.language)).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if count > 0 {
                    Text(count, format: .number).font(IumrahType.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.iumrahSecurityBlue)
                }
            }
            .frame(minHeight: IumrahFoundation.Size.buttonHeight)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .tint(.primary)
    }

    private func row(_ right: FamilyRight, in group: FamilySharingGroup) -> some View {
        let selected = access.rights.contains(right)
        let requiresLocation = group == .position && right != .location && !access.rights.contains(.location)
        return Button {
            guard !requiresLocation else { return }
            access.set(right, enabled: !selected)
            IumrahHaptics.selection()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: IumrahFoundation.Space.sm) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Color.iumrahSecurityBlue : Color.iumrahMuted)
                    .frame(width: 22).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    Text(right.title(settings.language))
                    if right == .history && !requiresLocation {
                        Text(copy.historyHint).font(IumrahType.caption).foregroundStyle(Color.iumrahMuted)
                    }
                    if right == .location && access.locationPaused {
                        Text(copy.locationPaused).font(IumrahType.caption).foregroundStyle(Color.iumrahMuted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("family.permission." + right.rawValue)
        .disabled(requiresLocation)
        .opacity(requiresLocation ? 0.65 : 1)
    }
}
