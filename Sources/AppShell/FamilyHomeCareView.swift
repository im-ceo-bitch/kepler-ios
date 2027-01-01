import SwiftUI

/// A new message from the observer. Only the identifier crosses the sheet
/// boundary. Resolve the current grant again before rendering or sending.
struct FamilyHomeCareView: View {
    let invitationID: String
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.scenePhase) private var scene
    @ObservedObject private var network = IumrahConnectivityMonitor.shared

    @State private var name = ""
    @State private var contact = ""
    @State private var message = ""
    @State private var shareName = false
    @State private var shareStatus = false
    @State private var shareDates = false
    @State private var consentVersion: Int?
    @State private var attempt: FamilyCarePayload?
    @State private var submitting = false
    @State private var error: FamilyAccessError?
    @State private var sentWithContact: Bool?
    @State private var revealed = false
    @AccessibilityFocusState private var focusError: Bool

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var matches: Bool {
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }
    private var online: Bool { network.status != .offline }
    private var canSubmit: Bool { scene == .active && online && matches && sentWithContact == nil }
    private var current: FamilyAccessItem? {
        guard matches, family.verifiedAt != nil, family.lastError == nil,
              let item = family.received.first(where: { $0.id == invitationID }),
              item.state == "active", !item.paused, item.version != nil, (item.deadline ?? .distantFuture) > .now
        else { return nil }
        return item
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                if let sentWithContact {
                    confirmation(withContact: sentWithContact)
                } else if !online {
                    problem(.offline)
                } else if let failure = family.lastError {
                    problem(failure)
                } else if let item = current {
                    form(item)
                } else if family.isLoading || (matches && family.verifiedAt == nil) {
                    ProgressView().accessibilityLabel(copy.refresh)
                        .frame(maxWidth: .infinity, minHeight: 100)
                } else {
                    problem(FamilyAccessError(code: "TRIP_UNAVAILABLE"))
                }
            }
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .padding(IumrahDesign.pagePadding)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { if !submitting && sentWithContact == nil { await family.refresh() } }
        .navigationTitle(copy.careTitle)
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.iumrahPageBackground)
        .interactiveDismissDisabled(submitting)
        .privacySensitive()
        .opacity(scene == .active ? 1 : 0)
        .onChange(of: matches) { _, valid in if !valid { clear() } }
        .onChange(of: account.iumrahID) { _, _ in clear() }
        .onChange(of: invitationID) { _, _ in clear() }
        .onChange(of: canSubmit ? current?.version : nil, initial: true) { _, new in
            guard sentWithContact == nil, scene == .active, online, family.verifiedAt != nil,
                  family.lastError == nil else { return }
            guard let new else {
                if !family.isLoading { clear() }
                return
            }
            if let consentVersion, consentVersion != new {
                resetConsent()
                error = FamilyAccessError(code: "ACCESS_CHANGED")
            }
            consentVersion = new
        }
    }

    private func problem(_ failure: FamilyAccessError) -> some View {
        FamilyRecipientProblem(failure: failure) {
            network.refresh()
            Task { await family.refresh() }
        }
        .disabled(family.isLoading)
    }

    @ViewBuilder private func form(_ item: FamilyAccessItem) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(copy.careQuestion).font(IumrahType.cardTitle)
            if !item.sender.isEmpty {
                Text(copy.sharedTrip + " · " + item.sender)
                    .font(IumrahType.secondary).foregroundStyle(.secondary)
            }
            TextField(copy.careMessage, text: $message, axis: .vertical)
                .lineLimit(4...9)
                .iumrahField(.multiline, invalid: invalidMessage)
                .accessibilityIdentifier("family.care.message")
            if invalidMessage {
                invalidInput
            }
            Text("\(message.unicodeScalars.count) / \(FamilyCarePayload.messageLimit)")
                .font(IumrahType.caption).monospacedDigit()
                .foregroundStyle(invalidMessage ? Color.red : Color.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(copy.carePrivacy).font(IumrahType.secondary).foregroundStyle(.secondary)
        }
        .iumrahCard()
        .disabled(submitting)

        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            TextField(copy.careName, text: $name)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
                .iumrahField(symbol: "person", invalid: invalidName)
                .accessibilityIdentifier("family.care.name")
            if invalidName { invalidInput }
            TextField(copy.careContact, text: $contact)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.emailAddress)
                .iumrahField(symbol: "at", invalid: invalidContact)
                .accessibilityIdentifier("family.care.contact")
            Text(invalidContact ? copy.careInvalidContact : copy.careReply)
                .font(IumrahType.secondary)
                .foregroundStyle(invalidContact ? Color.red : Color.secondary)
        }
        .iumrahCard()
        .disabled(submitting)

        FamilyCareContext(item: item, language: settings.language, shareName: $shareName,
                          shareStatus: $shareStatus, shareDates: $shareDates)
            .disabled(submitting)
        if let error {
            Label(error.message(settings.language), systemImage: "exclamationmark.circle")
                .font(IumrahType.secondary)
                .accessibilityFocused($focusError)
                .accessibilityIdentifier("family.care.error")
        }
        Button {
            Task { await submit(item) }
        } label: {
            if submitting { ProgressView().accessibilityLabel(copy.careSend) }
            else { Text(copy.careSend) }
        }
        .buttonStyle(IumrahPrimaryButtonStyle())
        .disabled(submitting || !ready || consentVersion != item.version)
        .accessibilityIdentifier("family.care.send")
    }

    private func confirmation(withContact: Bool) -> some View {
        VStack(spacing: IumrahFoundation.Space.md) {
            IumrahSuccessMark(revealed: revealed).onAppear { revealed = true }
            Text(copy.careDone).font(IumrahType.cardTitle)
            Text(withContact ? copy.careWillReply : copy.careNoReply)
                .font(IumrahType.secondary).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .iumrahCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("family.care.sent")
    }

    private var invalidMessage: Bool {
        FamilyCarePayload.clean(message, limit: FamilyCarePayload.messageLimit, multiline: true) == nil
    }
    private var invalidName: Bool {
        FamilyCarePayload.clean(name, limit: FamilyCarePayload.nameLimit) == nil
    }
    private var invalidContact: Bool { FamilyCarePayload.contactValue(contact) == nil }
    private var invalidInput: some View {
        Text(FamilyAccessError.invalid.message(settings.language)).font(IumrahType.secondary).foregroundStyle(.red)
    }
    private var ready: Bool {
        !invalidName && !invalidMessage && !invalidContact &&
            !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func resetConsent() {
        shareName = false
        shareStatus = false
        shareDates = false
        attempt = nil
    }

    private func clear() {
        name = ""
        contact = ""
        message = ""
        resetConsent()
        error = nil
        consentVersion = nil
        sentWithContact = nil
        revealed = false
    }

    @MainActor private func submit(_ displayed: FamilyAccessItem) async {
        guard !submitting, ready, canSubmit, let item = current, item.id == displayed.id,
              item.version == displayed.version, item.version == consentVersion else { return }
        submitting = true
        error = nil
        defer { submitting = false }
        do {
            func payload(_ key: String) throws -> FamilyCarePayload {
                guard let payload = FamilyCarePayload(
                    requestKey: key, language: settings.language.rawValue,
                    name: name, contact: contact, message: message,
                    shareName: shareName && !item.sender.isEmpty,
                    shareStatus: shareStatus && item.access.allows(.status) && item.tripStatus != nil,
                    shareDates: shareDates && item.access.allows(.route) && copy.travelDates(item) != nil
                ) else { throw FamilyAccessError.invalid }
                return payload
            }
            // A timeout never duplicates a ticket when the original message is retried.
            var request = try payload(attempt?.requestKey ?? FamilyAccessRandom.secret())
            if let attempt, attempt != request { request = try payload(FamilyAccessRandom.secret()) }
            attempt = request
            try await family.submitCare(id: item.id, revision: item.revision, payload: request)
            guard matches, invitationID == item.id else { return }
            clear()
            sentWithContact = !request.contact.isEmpty
            IumrahHaptics.success()
        } catch is CancellationError {
            return
        } catch {
            let failure = FamilyAccessError.sanitized(error)
            self.error = failure
            focusError = true
            IumrahHaptics.error()
            if ["ACCESS_CHANGED", "ACCESS_DENIED", "TRIP_UNAVAILABLE", "WRONG_RECIPIENT"].contains(failure.code) {
                resetConsent()
                await family.refresh()
            }
        }
    }
}

// Isolate localized date formatting from keystrokes in the question fields.
private struct FamilyCareContext: View {
    let item: FamilyAccessItem
    let language: AppSettingsStore.Language
    @Binding var shareName: Bool
    @Binding var shareStatus: Bool
    @Binding var shareDates: Bool

    private var copy: FamilyObserverCopy { .init(language: language) }

    var body: some View {
        let status = item.access.allows(.status) ? item.tripStatus : nil
        let dates = item.access.allows(.route) ? copy.travelDates(item) : nil
        if !item.sender.isEmpty || status != nil || dates != nil {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                Text(copy.careContext).font(IumrahType.cardTitle)
                if !item.sender.isEmpty {
                    choice(copy.carePilgrim, item.sender, $shareName)
                }
                if let status {
                    choice(copy.careStatus, copy.tripStatus(status), $shareStatus)
                }
                if let dates {
                    choice(copy.careDates, dates, $shareDates)
                }
                Text(copy.careContextHint).font(IumrahType.secondary).foregroundStyle(.secondary)
            }
            .iumrahCard()
        }
    }

    private func choice(_ label: String, _ value: String, _ selected: Binding<Bool>) -> some View {
        Toggle(isOn: selected) {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                Text(label).font(IumrahType.body)
                Text(value).font(IumrahType.secondary).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
