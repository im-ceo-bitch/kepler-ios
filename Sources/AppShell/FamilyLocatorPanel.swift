import SwiftUI

/// A local drawer keeps the native tab bar and the map interactive. Only
/// the header owns the pan gesture, so vertical scrolling remains native.
struct FamilyLocatorPanel: View {
    let available: Double
    let rows: [FamilyLocatorMapRow]
    let current: FamilyLocatorMapRow?
    let layer: FamilyLocatorMapLayer
    let series: FamilyLocatorSeries
    let now: Date
    @Binding var detent: FamilyLocatorMapDetent
    @Binding var hours: Int
    @Binding var showNames: Bool
    @Binding var showRadius: Bool
    @Binding var receipts: [FamilyLocatorReceipt.Key: FamilyLocatorReceipt]
    let choose: (String?) -> Void
    let openInvitation: () -> Void

    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var home: FamilyHomeRoutes
    @Environment(\.familyHomeSnapshot) private var snapshot
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CGFloat = 0

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var large: Bool { typeSize.isAccessibilitySize }
    private var height: CGFloat {
        let resting = detent.height(in: available, largeText: large)
        let low = FamilyLocatorMapDetent.compact.height(in: available, largeText: large)
        let high = FamilyLocatorMapDetent.expanded.height(in: available, largeText: large)
        return CGFloat(min(high, max(low, resting - Double(drag))))
    }

    private var shape: UnevenRoundedRectangle {
        .init(topLeadingRadius: IumrahFoundation.Radius.card, topTrailingRadius: IumrahFoundation.Radius.card)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if detent != .compact || drag < -12 {
                ScrollView {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                        if let row = current {
                            content(row)
                        } else {
                            Button(copy.allPeople) { choose(nil) }.buttonStyle(IumrahPrimaryButtonStyle())
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .padding(.bottom, IumrahFoundation.Space.lg)
                }
                .scrollBounceBehavior(.basedOnSize)
                .refreshable {
                    await family.refresh()
                    if layer == .history { series.retry() }
                }
                .id(current?.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: height, alignment: .top)
        .background(Color.iumrahCardBackground)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75).allowsHitTesting(false))
        .shadow(color: Color.black.opacity(0.08), radius: 15, y: -3)
        .accessibilityIdentifier("family.locator.panel")
    }

    private var header: some View {
        Button {
            switch detent {
            case .compact: move(.middle)
            case .middle: move(.expanded)
            case .expanded: move(.compact)
            }
        } label: {
            VStack(spacing: 10) {
                Capsule().fill(Color.secondary.opacity(0.35)).frame(width: 36, height: 5)
                HStack(spacing: IumrahFoundation.Space.sm) {
                    Image(systemName: current?.signal?.kind == "help" ? "exclamationmark.bubble.fill" :
                            (layer == .position ? current?.symbol ?? "lock" : layer.symbol))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(statusColor)
                        .frame(width: 44, height: 44)
                        .background(statusColor.opacity(0.10), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: current.map { copy.name($0.person) } ?? copy.locatorAccessEnded)
                            .font(.title3.bold()).lineLimit(1)
                        if let current, !large && available > 220 {
                            Text(verbatim: summary(current))
                                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: detent == .expanded ? "chevron.down" : "chevron.up")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 10).padding(.bottom, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHint(detent == .expanded ? copy.locatorHide : copy.locatorExpand)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(detent == .compact ? .middle : .expanded)
            case .decrement: move(detent == .expanded ? .middle : .compact)
            @unknown default: break
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 8)
                .updating($drag) { value, state, _ in state = value.translation.height }
                .onEnded { value in
                    move(detent.target(in: available, largeText: large, translation: Double(value.translation.height),
                                       predicted: Double(value.predictedEndTranslation.height)))
                })
    }

    private var statusColor: Color {
        if current?.signal?.kind == "help" { return .red }
        if layer == .plan { return .indigo }
        if layer == .history { return .blue }
        return current?.status == .recent ? .iumrahJourneyGreen : .secondary
    }

    private func summary(_ row: FamilyLocatorMapRow) -> String {
        if let signal = row.signal, signal.kind == "help" { return copy.helpMessage + " · " + copy.locatorTime(signal.at) }
        switch layer {
        case .position: return copy.locatorAge(row, now: now)
        case .plan: return row.places.isEmpty ? copy.locatorNoStops : copy.locatorLayer(.plan) + " · " + String(row.places.count)
        case .history:
            if !row.permits(.history, now: now) { return copy.locatorHistoryClosed }
            return copy.locatorLayer(.history) + " · " + copy.locatorPeriod(hours)
        }
    }

    private func move(_ destination: FamilyLocatorMapDetent) {
        guard detent != destination else { return }
        withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.entrance) { detent = destination }
        IumrahHaptics.selection()
    }

    @ViewBuilder private func content(_ row: FamilyLocatorMapRow) -> some View {
        if large || available <= 220 {
            Text(verbatim: copy.name(row.person)).font(.title2.bold())
            Text(verbatim: summary(row)).font(.subheadline).foregroundStyle(.secondary)
        }
        if let message = row.signal, message.kind == "help" {
            signal(message)
        }
        switch layer {
        case .position: readings(row)
        case .plan: itinerary(row)
        case .history: history(row)
        }
        if let message = row.signal, message.kind != "help" {
            signal(message)
        }
        FamilyLocatorActions(row: row, now: now, receipts: $receipts)
            .id(row.id + "/" + String(row.item.revision))
        if detent == .expanded {
            expanded(row)
        } else {
            Button { move(.expanded) } label: {
                Label(copy.locatorExpand, systemImage: "chevron.up")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private func readings(_ row: FamilyLocatorMapRow) -> some View {
        if let point = row.point {
            let stamp = copy.locatorTime(point.measuredAt)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Label(stamp, systemImage: "clock")
                    Spacer(minLength: 0)
                    Text(copy.locatorAccuracy(point))
                    battery(point)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    Label(stamp, systemImage: "clock")
                    Text(copy.locatorAccuracy(point))
                    battery(point)
                }
            }
            .font(.subheadline.monospacedDigit())
            .fixedSize(horizontal: false, vertical: true)
        } else if row.status == .unavailable {
            Text(copy.locationInstructions).font(IumrahType.secondary).foregroundStyle(.secondary)
        }
        if let end = row.sessionEnd {
            Label(copy.locatorSharingUntil + " " + copy.locatorTime(end.timeIntervalSince1970 * 1000),
                  systemImage: "timer")
                .font(IumrahType.secondary).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func battery(_ point: FamilySharedPoint) -> some View {
        if let value = point.batteryPercent {
            Label(String(value) + "%", systemImage: value < 25 ? "battery.25percent" : value < 75 ? "battery.50percent" : "battery.100percent")
                .accessibilityLabel(FamilyRight.battery.title(settings.language) + " " + String(value) + "%")
        }
    }

    private func signal(_ value: FamilySharedDetails.Signal) -> some View {
        let help = value.kind == "help"
        let message = help ? copy.helpMessage : (value.kind == "arrived" ? copy.arrivedMessage : copy.okMessage)
        return VStack(alignment: .leading, spacing: 4) {
            Label(message, systemImage: help ? "exclamationmark.bubble.fill" : "checkmark.bubble")
                .font(.headline).foregroundStyle(help ? Color.red : Color.primary)
            Text(copy.personalMessage + " · " + copy.locatorTime(value.at))
                .font(.subheadline).foregroundStyle(.secondary)
            if help {
                Text(copy.locatorWarning).font(.subheadline)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func history(_ row: FamilyLocatorMapRow) -> some View {
        if row.permits(.history, now: now) {
            Picker(copy.locatorLayer(.history), selection: $hours) {
                ForEach([1, 8, 24], id: \.self) { value in Text(copy.locatorPeriod(value)).tag(value) }
            }
            .pickerStyle(.segmented)
            if let error = series.failure {
                FamilyRecipientProblem(failure: error, retry: series.retry)
            } else if series.loading && series.samples.isEmpty {
                ProgressView().frame(maxWidth: .infinity).accessibilityLabel(copy.refresh)
            } else if let first = series.samples.first, let last = series.samples.last {
                Label(first.measuredAt == last.measuredAt ? copy.locatorTime(last.measuredAt)
                      : copy.locatorTime(first.measuredAt) + " – " + copy.locatorTime(last.measuredAt), systemImage: "clock")
                    .font(.subheadline.monospacedDigit())
                Text(copy.locatorHistoryNote).font(IumrahType.secondary).foregroundStyle(.secondary)
            } else {
                Text(copy.locatorNoReadings).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func itinerary(_ row: FamilyLocatorMapRow) -> some View {
        Text(copy.locatorPlanNote).font(IumrahType.secondary).foregroundStyle(.secondary)
        ForEach(row.places.indices, id: \.self) { index in
            let place = row.places[index]
            Label(copy.locatorStop(place), systemImage: place.mapSymbol).font(IumrahType.body)
        }
    }

    @ViewBuilder private func expanded(_ row: FamilyLocatorMapRow) -> some View {
        if rows.count > 1 {
            Divider()
            Text(copy.peopleTitle).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(rows) { person in
                Button { choose(person.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: person.signal?.kind == "help" ? "exclamationmark.bubble.fill" : person.symbol)
                            .foregroundStyle(person.signal?.kind == "help" ? Color.red : Color.primary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: copy.name(person.person)).font(.headline)
                            Text(person.signal?.kind == "help" ? copy.helpMessage : copy.locatorAge(person, now: now))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if row.id == person.id { Image(systemName: "checkmark") }
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        let events = snapshot.recent.filter {
            guard $0.personID == row.id, $0.source != .personal else { return false }
            if $0.source == .device {
                return row.permits(.arrivals, now: now) && now.timeIntervalSince($0.at) < 86_400
                    && (row.item.locationUntil ?? .infinity) > now.timeIntervalSince1970 * 1000
            }
            return true
        }
        if !events.isEmpty {
            Divider()
            Text(copy.recentEvents).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(events.prefix(6)) { event in
                Button { home.present(.event(event.id)) } label: {
                    FamilyHomeEventRow(event: event, person: nil)
                }
                .buttonStyle(.plain)
            }
        }
        Divider()
        if layer == .position {
            Toggle(copy.locatorShowRadius, isOn: $showRadius).frame(minHeight: 44)
            Toggle(copy.locatorShowNames, isOn: $showNames).frame(minHeight: 44)
        }
        FamilyHomeOptions(person: row.person)
            .id(row.id + "/" + String(row.item.revision))
        Button { home.present(.person(row.id)) } label: {
            Label(copy.sharedTrip, systemImage: "suitcase.rolling")
        }
        .buttonStyle(IumrahSecondaryButtonStyle())
        Button(action: openInvitation) { Label(copy.open, systemImage: "person.badge.plus") }
            .buttonStyle(IumrahSecondaryButtonStyle())
    }
}
