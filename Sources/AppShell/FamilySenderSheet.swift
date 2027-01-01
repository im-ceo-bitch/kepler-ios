import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import UniformTypeIdentifiers
import UIKit

struct FamilySenderSheet: View {
    let owner: String
    @Binding private var secrets: [String: String]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var access: FamilyAccessStore
    @EnvironmentObject private var publisher: FamilyLocationPublisher
    @State private var currentID: String?
    @State private var path: [Page] = []
    @State private var bookingID = ""
    @State private var method: Method = .link
    @State private var contact = ""
    @State private var adult = false
    @State private var verification = ""
    @State private var busy = false
    @State private var error: String?
    @State private var confirmRevocation = false
    @State private var draft = FamilyGrant.standard
    @State private var alias = ""
    @State private var editing: FamilyAccessItem?
    @State private var replacingRevision: Int?
    @AccessibilityFocusState private var focusError: Bool

    private enum Method: Hashable { case link, email, phone }
    private enum Page: Hashable { case details, recipient, permissions, review }

    init(owner: String, invitationID: String?, secrets: Binding<[String: String]>) {
        self.owner = owner
        _currentID = State(initialValue: invitationID)
        _secrets = secrets
    }

    private var copy: FamilySenderCopy { .init(language: settings.language) }
    private var sharing: FamilySharingCopy { .init(language: settings.language) }
    private var current: FamilyAccessItem? { access.sent.first { $0.id == currentID } }
    private var trips: [FamilySenderTrip] {
        FamilySenderTrips.choices(bookings, account, access, owner: owner, language: settings.language)
    }
    private var chosen: FamilySenderTrip? { trips.first { $0.id == bookingID } }
    private var label: String? {
        let trimmed = FamilySenderPolicy.cleanLabel(alias).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
    private var recipient: String? {
        method == .link ? nil : FamilySenderPolicy.contact(contact, phone: method == .phone)
    }
    private var authorized: Bool {
        account.iumrahID == owner && account.isAuthenticated && !bookings.journeySnapshot.presentation.isPreview
            && access.matchesAccount(token: account.bearerToken, owner: owner)
    }
    private var stale: Bool {
        guard let currentID else { return false }
        guard let current, !access.pendingRevocations.contains(currentID),
              current.bookingID == bookingID,
              current.revision == (editing?.revision ?? replacingRevision) else { return true }
        if let editing { return editing.state != current.state }
        return current.state == "active"
    }
    private var eligible: Bool {
        guard authorized, let chosen, !stale else { return false }
        if let current, (current.personalOnly == true) != chosen.personal { return false }
        if editing != nil { return true }
        guard method == .link || recipient != nil else { return false }
        return currentID == nil || current?.addressed == (method != .link)
    }
    private var readyToSave: Bool {
        guard eligible, draft.isValid, !busy else { return false }
        if let editing { return draft != editing.access || label != editing.label }
        return adult
    }

    var body: some View {
        NavigationStack(path: $path) {
            page(currentID == nil ? .recipient : .details)
                .navigationDestination(for: Page.self) { page($0) }
        }
        .interactiveDismissDisabled(busy)
        .privacySensitive()
        .opacity(scene == .background ? 0 : 1)
        .overlay { if busy { ProgressView().padding().background(.regularMaterial, in: Circle()) } }
        .onAppear {
            if currentID == nil, bookingID.isEmpty {
                let active = bookings.journeySnapshot(accountToken: account.bearerToken)?.actualBookingID
                if let trip = trips.first(where: { $0.id == active }) ?? trips.first { select(trip) }
            }
        }
        .onChange(of: authorized) { _, valid in if !valid { dismiss() } }
        .onChange(of: current?.state) { _, state in
            verification = ""
            if state != "issued", let currentID { secrets.removeValue(forKey: currentID) }
        }
        .onChange(of: current?.revision) { _, _ in verification = "" }
        .onChange(of: path) { _, next in
            error = nil
            if next.isEmpty { editing = nil; replacingRevision = nil }
        }
        .onChange(of: error) { _, value in focusError = value != nil }
        .task(id: scene == .active && authorized ? currentID : nil) {
            guard scene == .active, currentID != nil, authorized else { return }
            while !Task.isCancelled {
                if !busy { await access.refreshIfStale(after: 7) }
                let waiting = current?.state == "pending" || current?.state == "issued"
                do { try await Task.sleep(for: .seconds(waiting ? 8 : 45)) } catch { return }
            }
        }
    }

    private func title(_ page: Page) -> String {
        switch page {
        case .details: return copy.invitation
        case .recipient: return copy.title
        case .permissions: return sharing.permissions
        case .review: return sharing.preview
        }
    }

    private func page(_ step: Page) -> some View {
        VStack(spacing: 0) {
            if let error {
                Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                    .font(IumrahType.secondary)
                    .accessibilityFocused($focusError)
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .padding(.top, IumrahFoundation.Space.xs)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                    if !authorized {
                        Text(copy.unavailable)
                    } else if step == .details {
                        if let item = current {
                            details(item)
                        } else {
                            Text(copy.unavailable)
                            refreshButton
                        }
                    } else if stale {
                        Text(sharing.changed)
                        Button(sharing.back) { path.removeAll() }.buttonStyle(IumrahSecondaryButtonStyle())
                    } else {
                        compose(step)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 540, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
                .disabled(busy)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.iumrahPageBackground)
        .navigationTitle(title(step))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .frame(minWidth: IumrahFoundation.Size.minimumTapTarget, minHeight: IumrahFoundation.Size.minimumTapTarget)
                }
                .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                .disabled(busy)
            }
        }
    }

    @ViewBuilder private func compose(_ step: Page) -> some View {
        let total = editing == nil ? 3 : 2
        let index = step == .review ? total : step == .permissions ? total - 1 : 1
        IumrahFoundationCompactSteps(total: total, current: index, language: settings.language)
        if trips.isEmpty || (step != .recipient && chosen == nil) {
            Text(copy.noTrips).foregroundStyle(Color.iumrahMuted)
        } else if step == .recipient {
            tripPicker
            contactPicker
            Button(sharing.next) { path.append(.permissions) }
                .buttonStyle(IumrahPrimaryButtonStyle()).disabled(!eligible)
                .accessibilityIdentifier("family.sender.next")
        } else if let chosen, step == .permissions {
            if let editing {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    Text(copy.recipient(editing)).font(.headline)
                    tripInfo(chosen)
                    aliasField
                }.iumrahCard()
            }
            if chosen.personal { Text(sharing.personal).font(IumrahType.secondary) }
            FamilySharingEditor(access: $draft, personalOnly: chosen.personal)
            if !draft.isValid { Text(sharing.empty).font(IumrahType.secondary) }
            Button(sharing.preview) { path.append(.review) }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(!draft.isValid || !eligible)
                .accessibilityIdentifier("family.sender.preview")
        } else if let chosen, step == .review {
            summary(chosen)
            FamilySharingReview(access: draft, paused: editing?.paused == true)
            if editing == nil {
                Toggle(copy.adult, isOn: $adult).tint(Color.iumrahSecurityBlue)
                    .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
            }
            Button(editing != nil ? sharing.save : currentID == nil ? copy.create : copy.replace) {
                Task { await commit() }
            }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(!readyToSave)
                .accessibilityIdentifier(editing == nil ? "family.sender.issue" : "family.sender.save")
        }
    }

    private var tripPicker: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(copy.trip).font(.headline)
            if currentID == nil {
                ForEach(trips) { trip in
                    Button {
                        guard bookingID != trip.id else { return }
                        select(trip)
                        IumrahHaptics.selection()
                    } label: {
                        HStack(spacing: IumrahFoundation.Space.sm) {
                            Image(systemName: trip.id == bookingID ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(trip.id == bookingID ? Color.iumrahSecurityBlue : Color.iumrahMuted)
                                .accessibilityHidden(true)
                            tripInfo(trip)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .multilineTextAlignment(.leading)
                        .accessibilityAddTraits(trip.id == bookingID ? .isSelected : [])
                }
            } else if let chosen {
                tripInfo(chosen)
            } else {
                Text(copy.unavailable)
            }
        }.iumrahCard()
    }

    private func select(_ trip: FamilySenderTrip) {
        bookingID = trip.id
        draft = trip.personal ? FamilyGrant(rights: [], duration: .trip) : .standard
        adult = false
        error = nil
    }

    private var aliasField: some View {
        TextField(sharing.alias, text: $alias)
            .accessibilityLabel(sharing.alias)
            .autocorrectionDisabled()
            .iumrahField(symbol: "person")
            .onChange(of: alias) { _, raw in
                let name = FamilySenderPolicy.cleanLabel(raw)
                if name != raw { alias = name }
            }
    }

    private var contactPicker: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(copy.recipientTitle).font(.headline)
            aliasField
            if currentID == nil || current?.addressed == true {
                if typeSize.isAccessibilitySize { methodPicker.pickerStyle(.menu) }
                else { methodPicker.pickerStyle(.segmented) }
            }
            if method != .link {
                TextField(method == .phone ? "+998 90 123 45 67" : "name@example.com", text: $contact)
                    .accessibilityLabel(method == .phone ? copy.phone : copy.email)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(method == .phone ? .numbersAndPunctuation : .emailAddress)
                    .textContentType(nil)
                    .environment(\.layoutDirection, .leftToRight)
                    .iumrahField(symbol: method == .phone ? "phone" : "envelope")
                    .onChange(of: contact) { _, value in
                        if value.count > 254 { contact = String(value.prefix(254)) }
                        error = nil
                    }
                    .id(method)
                if !contact.isEmpty && recipient == nil {
                    Text(FamilyAccessError(code: "INVALID_CONTACT").message(settings.language))
                        .font(IumrahType.caption).foregroundStyle(Color.iumrahMuted)
                }
            }
            Text(method == .link ? copy.openHint : copy.addressedHint)
                .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
            if currentID != nil { Text(copy.replacing).font(IumrahType.secondary.weight(.semibold)) }
        }.iumrahCard()
    }

    private func tripInfo(_ trip: FamilySenderTrip) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
            Text(trip.label)
            Text(trip.summary).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var methodPicker: some View {
        Picker(copy.recipientTitle, selection: $method) {
            if currentID == nil { Text(copy.link).tag(Method.link) }
            Text(copy.email).tag(Method.email)
            Text(copy.phone).tag(Method.phone)
        }.onChange(of: method) { _, _ in contact = ""; error = nil }
    }

    private func summary(_ trip: FamilySenderTrip) -> some View {
        let end = editing?.access.duration == draft.duration
            ? editing?.validUntil
            : FamilySenderPolicy.validThrough(draft.duration, tripEnd: trip.endDate)
        return VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            if let label { Text(verbatim: label).font(.headline) }
            Text(editing.map { copy.recipient($0) } ?? recipient ?? copy.link).font(IumrahType.secondary)
            tripInfo(trip)
            if let end {
                Label(sharing.validUntil + " " + copy.deadlineLabel(end), systemImage: "clock")
                    .font(IumrahType.secondary)
            }
        }.iumrahCard()
    }

    @ViewBuilder private func details(_ item: FamilyAccessItem) -> some View {
        let state = FamilySenderPolicy.state(item.state, deadline: item.expiresAt)
        let trip = trips.first { $0.id == item.bookingID && $0.personal == (item.personalOnly == true) }
        let revoking = access.pendingRevocations.contains(item.id)
        let live = state == "issued" || state == "pending" || state == "active"
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            if let name = item.label { Text(verbatim: name).font(IumrahType.cardTitle) }
            Text(copy.recipient(item))
            if revoking {
                Label(sharing.pending, systemImage: "clock").font(.headline)
            } else if live && item.paused {
                Label(sharing.paused, systemImage: "pause.circle").font(.headline)
            } else {
                Label(copy.status(state), systemImage: copy.symbol(state)).font(.headline)
            }
            if let time = copy.time(item) {
                Text(time).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
            }
            if let trip {
                Divider().padding(.vertical, IumrahFoundation.Space.xxs)
                tripInfo(trip)
            }
        }.iumrahCard()
        if revoking {
            Button(sharing.retry) { Task { await revokeAccess(item) } }
                .buttonStyle(IumrahSecondaryButtonStyle())
        } else {
            if error == nil, let last = access.lastError {
                Label(last.message(settings.language), systemImage: "exclamationmark.circle")
                    .font(IumrahType.secondary)
            }
            if live, state == "active" || item.paused {
                // A missing local booking must never hide the stop control.
                activeControls(item)
            }
            if let trip {
                if live {
                    if state == "issued" && !item.paused {
                        if let code = secrets[item.id], let url = FamilySenderPolicy.shareURL(code) {
                            FamilySenderShare(url: url, code: code, deadline: min(item.expiresAt, item.validUntil ?? item.expiresAt), copy: copy)
                        } else {
                            Text(copy.privateLink).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                        }
                    }
                    FamilySharingReview(access: item.access, paused: item.paused)
                    Button(sharing.edit) {
                        select(trip)
                        editing = item
                        draft = item.access
                        alias = item.label ?? ""
                        path = [.permissions]
                    }.buttonStyle(IumrahSecondaryButtonStyle())
                        .accessibilityIdentifier("family.sender.edit")
                    if state == "pending" && !item.paused { confirmation(item) }
                }
                if state != "active" && state != "completed" {
                    Button(copy.replace) {
                        select(trip)
                        alias = ""
                        editing = nil
                        replacingRevision = item.revision
                        method = item.addressed ? (item.maskedContact?.contains("@") == false ? .phone : .email) : .link
                        contact = ""
                        path = [.recipient]
                    }.buttonStyle(IumrahSecondaryButtonStyle())
                }
            }
            if live || state == "completed" { revokeButton(item) }
            if state == "issued" || state == "pending" || access.lastError != nil || trip == nil {
                refreshButton
            }
        }
    }

    @ViewBuilder private func activeControls(_ item: FamilyAccessItem) -> some View {
        Button {
            Task { await changePause(item, locationOnly: false) }
        } label: {
            Label(item.paused ? sharing.resume : sharing.pause, systemImage: item.paused ? "play.circle" : "pause.circle")
        }
        .buttonStyle(IumrahSecondaryButtonStyle())
        .accessibilityIdentifier("family.sender.pause")
        if !item.paused, item.state == "active", item.access.allows(.location) || item.requests?.isEmpty == false || access.pendingLocationStops.contains(item.id) {
            FamilyLocationControls(item: item)
                .id(item.id + "." + String(item.revision))
        }
        if !item.paused, item.state == "active", item.access.allows(.signals), item.canSendSignal == true {
            FamilySignalComposer(item: item).id(item.id + "." + String(item.revision))
        }
        if !item.paused, item.access.rights.contains(.location) {
            Button {
                Task { await changePause(item, locationOnly: true) }
            } label: {
                Label(item.access.locationPaused ? sharing.resumeLocation : sharing.pauseLocation,
                      systemImage: item.access.locationPaused ? "location" : "location.slash")
            }.buttonStyle(IumrahSecondaryButtonStyle())
                .accessibilityIdentifier("family.sender.pauseLocation")
            if item.state == "active", !item.access.locationPaused, item.canSendLocation == true,
               !publisher.isPublishing(item), !access.pendingLocationStops.contains(item.id), item.locationUntil == nil {
                FamilySinglePositionButton(item: item)
                    .id(item.id + "." + String(item.revision))
            }
        }
    }

    private func revokeButton(_ item: FamilyAccessItem) -> some View {
        let revoke = ["active","completed"].contains(item.state) ? copy.revoke : copy.cancel
        return Button(revoke, role: .destructive) { confirmRevocation = true }
            .frame(maxWidth: .infinity, minHeight: IumrahFoundation.Size.minimumTapTarget)
            .confirmationDialog(revoke, isPresented: $confirmRevocation, titleVisibility: .visible) {
                Button(revoke, role: .destructive) { Task { await revokeAccess(item) } }
                Button(IumrahNavigationCopy.close(settings.language), role: .cancel) {}
            } message: { Text(copy.revokeMessage) }
    }

    private var refreshButton: some View {
        Button { Task { error = nil; await access.refresh() } } label: {
            Label(copy.refresh, systemImage: "arrow.clockwise").frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.plain).disabled(access.isLoading)
    }

    private func confirmation(_ item: FamilyAccessItem) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(copy.verifyHint)
            TextField(copy.code, text: $verification)
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                .environment(\.layoutDirection, .leftToRight)
                .iumrahField(.oneTimeCode, symbol: "number")
                .onChange(of: verification) { _, raw in
                    let ascii = FamilySenderPolicy.digits(raw)
                    if ascii != raw { verification = ascii }
                    error = nil
                }
                .accessibilityIdentifier("family.sender.verification")
            // Never prefill the answer. The sender first asks the intended
            // recipient independently. Final validation is server-side.
            if verification.count == 6, verification == item.verificationCode {
                Label(copy.match, systemImage: "checkmark.circle").font(.subheadline.weight(.medium))
            }
            Button(copy.confirm) { Task { await approve(item) } }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(verification.count != 6)
                .accessibilityIdentifier("family.sender.confirm")
        }.iumrahCard()
    }

    private func commit() async {
        guard readyToSave, let token = account.bearerToken else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            if let editing {
                publisher.stop(id: editing.id)
                try await access.update(editing, access: draft, label: label, paused: editing.paused)
            } else {
                let result = try await access.issue(bookingID: bookingID, contact: recipient,
                                                    replacing: currentID, access: draft, label: label)
                guard authorized, token == account.bearerToken else { return }
                if let currentID { secrets.removeValue(forKey: currentID) }
                if result.item.state == "issued" { secrets[result.item.id] = result.code }
                currentID = result.item.id
            }
            guard authorized, token == account.bearerToken else { return }
            path.removeAll()
            contact = ""
            alias = ""
            adult = false
            verification = ""
            IumrahHaptics.success()
        } catch { await handleChangeFailure(error) }
    }

    private func changePause(_ item: FamilyAccessItem, locationOnly: Bool) async {
        guard authorized, !busy, current?.revision == item.revision, item.id == currentID,
              current?.state == item.state, item.state == "active" || item.paused,
              !access.pendingRevocations.contains(item.id) else { return }
        busy = true
        error = nil
        defer { busy = false }
        var grant = item.access
        let paused = locationOnly ? item.paused : !item.paused
        if locationOnly { grant.locationPaused.toggle() }
        do {
            publisher.stop(id: item.id)
            try await access.update(item, access: grant, label: item.label, paused: paused)
            if authorized { IumrahHaptics.success() }
        } catch { await handleChangeFailure(error) }
    }

    private func handleChangeFailure(_ failure: Error) async {
        guard authorized else { return }
        if let issue = failure as? FamilyAccessError, issue.code == "ACCESS_CHANGED" {
            await access.refresh()
            if authorized { error = sharing.changed }
        } else { fail(failure) }
    }

    private func approve(_ item: FamilyAccessItem) async {
        guard authorized, !busy, current?.id == item.id, current?.revision == item.revision, current?.state == "pending",
              trips.contains(where: { $0.id == item.bookingID }), verification.count == 6 else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await access.confirm(id: item.id, code: verification)
            verification = ""
            IumrahHaptics.success()
        } catch { await handleChangeFailure(error) }
    }

    private func revokeAccess(_ item: FamilyAccessItem) async {
        guard authorized, !busy, current?.id == item.id, current?.state == item.state else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            publisher.stop(id: item.id)
            try await access.revoke(id: item.id)
            secrets.removeValue(forKey: item.id)
            verification = ""
            IumrahHaptics.success()
        } catch {
            if access.pendingRevocations.contains(item.id) {
                secrets.removeValue(forKey: item.id)
                verification = ""
            } else {
                fail(error)
            }
        }
    }

    private func fail(_ failure: Error) {
        guard authorized, !(failure is CancellationError) else { return }
        if let issue = failure as? FamilyAccessError,
           !["INVITE_UNAVAILABLE", "INVITE_EXPIRED"].contains(issue.code) {
            error = issue.message(settings.language)
        } else {
            error = copy.unavailable
        }
        IumrahHaptics.error()
    }
}

private struct FamilySenderShare: View {
    let url: URL
    let code: String
    let deadline: Double
    let copy: FamilySenderCopy
    @Environment(\.scenePhase) private var scene
    @State private var qr: CGImage?
    @State private var copied = false

    var body: some View {
        VStack(spacing: IumrahFoundation.Space.sm) {
            if scene == .active, let qr {
                Image(decorative: qr, scale: 1)
                    .interpolation(.none).resizable().scaledToFit()
                    .frame(maxWidth: 190)
                    .padding(20).background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(copy.qr)
            }
            Text(copy.shareHint).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                .multilineTextAlignment(.center)
            ShareLink(item: url) { Label(copy.share, systemImage: "square.and.arrow.up") }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("family.sender.share")
            Button {
                let expiry = min(Date(timeIntervalSince1970: deadline / 1000), Date.now.addingTimeInterval(120))
                guard expiry > Date.now else { return }
                UIPasteboard.general.setItems([[UTType.plainText.identifier: code]],
                    options: [.localOnly: true, .expirationDate: expiry])
                IumrahHaptics.selection()
                copied = true
            } label: {
                Label(copied ? copy.copied : copy.copyCode, systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
            .accessibilityIdentifier("family.sender.copy")
        }
        .frame(maxWidth: .infinity)
        .task(id: url) {
            qr = nil
            let image = await FamilySenderQR.render(url.absoluteString)
            if !Task.isCancelled { qr = image }
        }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copied = false
        }
        .privacySensitive()
    }
}

private enum FamilySenderQR {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func render(_ text: String) async -> CGImage? {
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(text.utf8)
        generator.correctionLevel = "M"
        guard let output = generator.outputImage else { return nil }
        return context.createCGImage(output, from: output.extent)
    }
}
