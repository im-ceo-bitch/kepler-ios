import SwiftUI

struct FamilyRepeatSession: Identifiable {
    let id = UUID()
    let template: FamilyPackageTemplate
}

enum FamilyPackageDestination {
    case saved, catalog, plan(FamilyPackageTemplate)
}

struct FamilySavedPackagesLink: View {
    @EnvironmentObject private var home: FamilyHomeRoutes
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var family: FamilyAccessStore

    var body: some View {
        let copy = FamilyObserverCopy(language: settings.language)
        let available = !family.savedPackages.isEmpty || family.shelfError
        Button { home.openPackage(available ? .saved : .catalog) } label: {
            Label(available ? copy.templateTitle : copy.templateCatalogue,
                  systemImage: available ? "bookmark" : "shippingbox")
        }
        .buttonStyle(IumrahSecondaryButtonStyle())
        .accessibilityIdentifier("family.saved.open")
    }
}

/// Each press is checked against one live grant. The view never constructs a
/// reusable trip by copying the details or joining two family members.
struct FamilyPackageActions: View {
    let item: FamilyAccessItem
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var home: FamilyHomeRoutes
    @EnvironmentObject private var family: FamilyAccessStore
    @Environment(\.scenePhase) private var scene
    @State private var intent: FamilyPackagePurpose?
    @State private var confirmSave = false
    @State private var receipt: UUID?
    @State private var issue: FamilyAccessError?

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var canSave: Bool { item.access.allows(.saveTemplate) }
    private var canRepeat: Bool { item.access.allows(.repeatTrip) }
    private var visible: Bool {
        item.state == "active" && !item.paused && item.version != nil && (canSave || canRepeat)
    }
    private var hasChoices: Bool {
        guard let details = item.details else { return false }
        return details.route?.count == 3 || details.hotels?.isEmpty == false ||
            details.flights?.isEmpty == false || details.transfers?.isEmpty == false ||
            details.guide != nil || details.extras?.isEmpty == false
    }
    private var matches: Bool {
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }
    private var saved: Bool { family.savedPackages.contains { $0.id == receipt } }

    var body: some View {
        if visible {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                if hasChoices {
                    if canRepeat {
                        Text(copy.templateHelp).font(IumrahType.secondary)
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button { start(.repeatTrip) } label: {
                            if intent == .repeatTrip { ProgressView().accessibilityLabel(copy.newUmrahAction) }
                            else { Label(copy.newUmrahAction, systemImage: "suitcase") }
                        }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                        .accessibilityIdentifier("family.template.repeat")
                    }
                    if canSave {
                        if saved {
                            Label(copy.templateSuccess, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(Color.iumrahJourneyGreen).font(IumrahType.body.weight(.medium))
                            FamilySavedPackagesLink()
                        } else {
                            Button { confirmSave = true } label: {
                                if intent == .save { ProgressView().accessibilityLabel(copy.templateAction) }
                                else { Label(copy.templateAction, systemImage: "bookmark") }
                            }
                            .buttonStyle(IumrahActionButtonStyle(appearance: canRepeat ? .secondary : .primary))
                            .accessibilityIdentifier("family.template.save")
                        }
                    }
                } else {
                    Text(copy.templateEmpty).font(IumrahType.secondary)
                    FamilySavedPackagesLink()
                }
                if let issue {
                    Text(errorMessage(issue)).font(IumrahType.secondary).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(intent != nil || !matches || scene != .active)
            .confirmationDialog(copy.templateAction, isPresented: $confirmSave, titleVisibility: .visible) {
                Button(copy.templateAction) { start(.save) }
                Button(L10n.text("cancel", settings.language), role: .cancel) {}
            } message: {
                Text(copy.templateOnDevice + "\n\n" + (canRepeat ? copy.templateReuseNote : copy.templateViewOnly))
            }
            .task(id: intent) {
                guard let pending = intent else { return }
                await perform(pending)
            }
            .onDisappear { intent = nil; confirmSave = false }
        }
    }

    private func errorMessage(_ error: FamilyAccessError) -> String {
        switch error.code {
        case "TEMPLATE_EMPTY": return copy.templateEmpty
        case "PACKAGE_STORAGE": return copy.templateFailed
        default: return error.message(settings.language)
        }
    }

    private func start(_ purpose: FamilyPackagePurpose) {
        guard intent == nil, scene == .active, matches, item.access.allows(purpose.right) else { return }
        issue = nil
        intent = purpose
    }

    @MainActor private func perform(_ purpose: FamilyPackagePurpose) async {
        defer { if intent == purpose { intent = nil } }
        do {
            switch purpose {
            case .save:
                let record = try await family.savePackage(from: item)
                guard !Task.isCancelled, matches else { return }
                receipt = record.id
                IumrahHaptics.success()
            case .repeatTrip:
                let seed = try await family.prepareRepeat(from: item)
                guard !Task.isCancelled, matches, scene == .active else { return }
                IumrahHaptics.selection()
                home.openPackage(.plan(seed))
            }
        } catch {
            guard !Task.isCancelled, matches else { return }
            issue = .sanitized(error)
            IumrahHaptics.error()
        }
    }
}
