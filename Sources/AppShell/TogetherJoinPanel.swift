import SwiftUI

struct TogetherJoinPanel: View {
    let ticket: TogetherTicket
    @Binding var busy: Bool
    let scan: () -> Void
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @State private var generation = UUID()
    @State private var name = ""
    @State private var host: String?
    @State private var lifetime: TogetherInvitationLifetime?
    @State private var failure: FamilyAccessError?
    @State private var accepting = false
    @State private var foreground = false
    @FocusState private var editing: Bool
    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var current: Bool {
        switch together.sheet {
        case .scan: return true
        case .join(let shown): return shown.presentationID == ticket.presentationID
        default: return false
        }
    }
    private var valid: Bool { host != nil && (lifetime?.remaining() ?? 0) > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
            if let host {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    Label(copy.sender, systemImage: "person.2").foregroundStyle(.secondary)
                    Text(verbatim: host).font(IumrahType.display)
                        .accessibilityAddTraits(.isHeader)
                    Text(copy.togetherPrivacy).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading).iumrahCard()
                TextField(copy.togetherName, text: $name)
                    .font(IumrahType.body)
                    .textContentType(.givenName).textInputAutocapitalization(.words)
                    .autocorrectionDisabled().focused($editing)
                    .submitLabel(.done).onSubmit { editing = false }
                    .onChange(of: name) { _, value in
                        let safe = FamilySenderPolicy.cleanLabel(value)
                        if safe != value { name = safe }
                    }
                    .iumrahCard().disabled(busy)
                    .accessibilityIdentifier("together.join.name")
            }
            if let failure {
                Label(failure.message(settings.language), systemImage: "exclamationmark.circle")
                    .fixedSize(horizontal: false, vertical: true)
                if host == nil && [FamilyAccessError.offline, .unavailable].contains(failure) {
                    Button(FamilySharingCopy(language: settings.language).retry) { generation = UUID() }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                }
                Button(copy.scan, action: scan)
                    .buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
            }
            if host != nil {
                Text(copy.togetherAdult).font(IumrahType.secondary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    guard !busy, current, scene == .active else { return }
                    guard valid else { expire(); return }
                    editing = false
                    busy = true
                    accepting = true
                } label: {
                    if busy { ProgressView().tint(Color.iumrahPrimaryButtonText) }
                    else { Text(copy.accept) }
                }
                .buttonStyle(IumrahPrimaryButtonStyle()).disabled(busy)
                .accessibilityLabel(copy.accept)
                .accessibilityHint(copy.togetherAdult)
                .accessibilityIdentifier("together.join.accept")
            } else if failure == nil {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200).accessibilityLabel(copy.invitation)
            }
        }
        .onChange(of: scene, initial: true) { _, phase in
            if phase == .active { foreground = true }
            if phase == .background {
                foreground = false
                editing = false
                host = nil
                lifetime = nil
            }
        }
        .task(id: current && foreground ? generation : nil) {
            guard current, foreground, !Task.isCancelled else { return }
            failure = nil
            host = nil
            lifetime = nil
            do {
                let reply = try await together.preview(ticket)
                try Task.checkCancellation()
                guard current else { return }
                let sender = FamilySenderPolicy.cleanLabel(reply.host ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !sender.isEmpty, let expires = reply.expiresAt else { throw FamilyAccessError.unavailable }
                guard let lifetime = TogetherInvitationLifetime(expiresAt: expires) else { expire(); return }
                self.lifetime = lifetime
                host = sender
                try await Task.sleep(for: .seconds(lifetime.remaining()))
                if !busy && !Task.isCancelled && host != nil { expire() }
            } catch {
                if !Task.isCancelled { failure = .sanitized(error) }
            }
        }
        .task(id: accepting) {
            guard accepting else { return }
            defer { busy = false; accepting = false }
            guard current, scene == .active, !Task.isCancelled else { return }
            guard valid else { expire(); return }
            do {
                try await together.join(ticket, name: name)
                if !Task.isCancelled && scene == .active { IumrahHaptics.success() }
            } catch {
                guard !Task.isCancelled, current else { return }
                guard valid else { expire(); return }
                let problem = FamilyAccessError.sanitized(error)
                failure = problem
                if ["INVITE_EXPIRED", "INVITE_USED", "INVITE_UNAVAILABLE", "TRIP_UNAVAILABLE",
                    "ACCESS_DENIED", "WRONG_RECIPIENT"].contains(problem.code) {
                    host = nil
                    lifetime = nil
                }
            }
        }
    }

    private func expire() {
        editing = false
        host = nil
        lifetime = nil
        failure = .init(code: "INVITE_EXPIRED")
    }
}
