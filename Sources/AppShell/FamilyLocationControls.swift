import SwiftUI
import UIKit

/// The list, account and current version still have to match after dismissing
/// the confirmation sheet. A tap on a request never approves a response.
struct FamilyLocationControls: View {
    let item: FamilyAccessItem
    @EnvironmentObject private var publisher: FamilyLocationPublisher
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.openURL) private var openURL
    @State private var reviewing: FamilyAccessItem?
    @State private var approved: Approval?
    @State private var dismissing = false
    @State private var issue: FamilyAccessError?

    private struct Approval {
        let grant: FamilyAccessItem
        let scope: UUID
        let length: FamilyLocationLength
        let background: Bool
    }

    private var copy: FamilyLocationCopy { .init(language: settings.language) }
    private var identity: Bool {
        account.isAuthenticated && family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }
    private var authorized: Bool {
        identity && !family.pendingRevocations.contains(item.id) && !item.paused && item.state == "active" &&
        family.sent.contains { $0.id == item.id && $0.version == item.version && $0.state == "active" && !$0.paused }
    }
    private var available: Bool { authorized && scene == .active && family.lastError == nil }
    private var pending: Bool { family.pendingLocationStops.contains(item.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            if authorized, family.lastError == nil, let requests = item.requests, !requests.isEmpty {
                TimelineView(.periodic(from: .now, by: 15)) { timeline in
                    ForEach(["checkIn", "refresh"], id: \.self) { kind in
                        if let request = requests.first(where: { $0.kind == kind && $0.visible(to: item.access, now: timeline.date) }) {
                            requestRow(request)
                        }
                    }
                }
            }
            if let issue {
                Text(issue.message(settings.language)).font(IumrahType.secondary)
            }
            if identity, publisher.isPublishing(item) {
                live
            } else if identity, pending {
                Label(copy.confirmingStop, systemImage: "clock").font(IumrahType.secondary)
            } else if authorized, let end = item.locationUntil, end > Date.now.timeIntervalSince1970 * 1_000 {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    Label(copy.until(Date(timeIntervalSince1970: end / 1_000)), systemImage: "clock")
                        .font(.headline)
                    Text(copy.remote).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    stopButton {
                        guard let owner = account.iumrahID, identity else { return }
                        family.queueLocationStop(for: item, requestKey: nil,
                                                 until: Date(timeIntervalSince1970: end / 1_000), owner: owner)
                    }
                }.iumrahCard()
            } else if authorized, FamilyLocationPermit.allows(item, at: .now) {
                if case .ended(let reason) = publisher.states[item.id] { failure(reason) }
                Button {
                    guard available else { return }
                    IumrahHaptics.selection()
                    approved = nil
                    reviewing = item
                } label: {
                    Label(copy.share, systemImage: "location.circle")
                }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .disabled(!available)
                .accessibilityIdentifier("family.location.configure")
            }
        }
        .privacySensitive()
        .sheet(item: $reviewing, onDismiss: beginIfApproved) { grant in
            FamilyLocationConsentView(item: grant) { length, background in
                guard available, !pending, item.id == grant.id, item.version == grant.version,
                      item.access == grant.access else { return }
                approved = Approval(grant: grant, scope: family.locatorIdentity,
                                    length: length, background: background)
            }
        }
        .onChange(of: available) { _, ready in
            if !ready { reviewing = nil; approved = nil; issue = nil }
        }
        .onChange(of: item.version) { _, _ in reviewing = nil; approved = nil; issue = nil }
    }

    private func beginIfApproved() {
        defer { approved = nil }
        guard let approved, available, !pending, approved.scope == family.locatorIdentity,
              item.id == approved.grant.id, item.version == approved.grant.version,
              item.access == approved.grant.access else { return }
        publisher.start(approved.grant, length: approved.length, background: approved.background,
                        family: family, account: account)
    }

    @ViewBuilder private var live: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            if case let .active(until, background, last, delayed, updating) = publisher.states[item.id] {
                Label(delayed ? copy.delayed : (last == nil ? copy.locating : copy.live),
                      systemImage: delayed ? "exclamationmark.circle" : "location.fill")
                    .font(.headline)
                Text(copy.until(until)).font(IumrahType.secondary.weight(.medium))
                if let last {
                    Text(copy.lastSent + " · " + copy.time(last)).font(IumrahType.secondary)
                }
                Text(background ? copy.background : copy.foregroundHint)
                    .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                if updating { ProgressView(copy.locating) }
            } else {
                ProgressView(copy.connecting)
            }
            stopButton { publisher.stop(id: item.id) }
        }
        .iumrahCard()
        .accessibilityIdentifier("family.location.live")
    }

    private func stopButton(_ action: @escaping () -> Void) -> some View {
        Button(role: .destructive) {
            action()
            IumrahHaptics.soft()
        } label: {
            Label(copy.stop, systemImage: "stop.circle")
        }
        .buttonStyle(IumrahActionButtonStyle(appearance: .destructive))
        .accessibilityIdentifier("family.location.stop")
    }

    private func requestRow(_ request: FamilyLocatorRequest) -> some View {
        let refresh = request.kind == "refresh"
        return VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            Label(refresh ? copy.refreshAsked : copy.checkIn, systemImage: refresh ? "location" : "bubble.left")
                .font(.headline)
            Text(copy.time(Date(timeIntervalSince1970: request.at / 1_000)))
                .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
            if refresh, case .active(_, _, _, _, false) = publisher.states[item.id] {
                Button(copy.refresh) {
                    publisher.refreshNow(for: item)
                    IumrahHaptics.selection()
                }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .disabled(!available || pending)
                .accessibilityIdentifier("family.location.refresh")
            }
            Button(copy.dismiss) {
                guard !dismissing, available else { return }
                dismissing = true
                issue = nil
                Task { @MainActor in
                    defer { dismissing = false }
                    guard available else { return }
                    do {
                        try await family.acknowledge(request, for: item)
                        IumrahHaptics.selection()
                    } catch {
                        if authorized { issue = .sanitized(error) }
                    }
                }
            }
            .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
            .disabled(!available || dismissing)
            .accessibilityIdentifier("family.request.dismiss." + request.kind)
        }.iumrahCard()
    }

    private func failure(_ reason: FamilyLocationPublisher.Failure) -> some View {
        let text: String
        switch reason {
        case .denied: text = copy.denied
        case .interrupted: text = copy.interrupted
        case .timeout: text = copy.timeout
        case .unavailable: text = FamilyObserverCopy(language: settings.language).fixUnavailable
        case .server(let error): text = error.message(settings.language)
        }
        return VStack(alignment: .leading) {
            Label(text, systemImage: "exclamationmark.circle").font(IumrahType.secondary)
            if reason == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Button(copy.settings) { openURL(url) }.frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
            }
        }
    }
}

private struct FamilyLocationConsentView: View {
    let item: FamilyAccessItem
    let approve: (FamilyLocationLength, Bool) -> Void
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var length: FamilyLocationLength = .hour
    @State private var background = false

    private var copy: FamilyLocationCopy { .init(language: settings.language) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                        Text(verbatim: item.label ?? FamilySenderCopy(language: settings.language).recipient(item))
                            .font(IumrahType.cardTitle)
                        let data: [FamilyRight] = [.location, .history, .battery, .arrivals]
                        Text(data.filter { item.access.allows($0) }.map { $0.title(settings.language) }.joined(separator: " · "))
                            .font(IumrahType.secondary)
                        if item.access.allows(.history) {
                            Text(FamilySharingCopy(language: settings.language).historyHint)
                                .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).iumrahCard()
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                        Picker(copy.period, selection: $length) {
                            ForEach(FamilyLocationLength.allCases, id: \.self) { period in
                                Text(copy.duration(period)).tag(period)
                            }
                        }
                        .pickerStyle(.inline)
                        .accessibilityIdentifier("family.location.duration")
                        if let end = length.end(for: item, at: .now) {
                            Label(copy.until(end), systemImage: "clock").font(IumrahType.secondary)
                        }
                        if FamilyLocationPublisher.backgroundSupported {
                            Divider()
                            Toggle(copy.background, isOn: $background)
                                .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                                .accessibilityIdentifier("family.location.background")
                        }
                        Text(background ? copy.backgroundHint : copy.foregroundHint)
                            .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    }
                    .iumrahCard()
                    Button(copy.start) {
                        approve(length, background)
                        dismiss()
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("family.location.start")
                }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(copy.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("cancel", settings.language)) { dismiss() }
                }
            }
        }
        .privacySensitive()
    }
}
