import SwiftUI

/// Shared by both versions of the Packages tab. Opening the shelf is a local
/// operation. It does not refresh the public catalogue or change its filters.
struct FamilyPackageCatalogButton: View {
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore

    var body: some View {
        if family.matchesAccount(token: account.bearerToken, owner: account.iumrahID),
           !family.savedPackages.isEmpty || family.shelfError {
            Button {
                IumrahHaptics.selection()
                chrome.showsFamilyPackages = true
            } label: {
                HStack(spacing: IumrahFoundation.Space.sm) {
                    Image(systemName: "bookmark").font(.title3)
                    Text(FamilyObserverCopy(language: settings.language).templateTitle)
                        .font(IumrahType.body.weight(.semibold))
                    Spacer(minLength: 0)
                    if !family.savedPackages.isEmpty {
                        Text(verbatim: String(family.savedPackages.count))
                            .font(IumrahType.secondary.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    FamilyHomeChevron()
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .iumrahCard()
            .padding(.bottom, IumrahFoundation.Space.md)
            .privacySensitive()
            .accessibilityIdentifier("family.catalog.saved")
        }
    }
}

struct FamilySavedPackagesView: View {
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var removal: UUID?
    @State private var failure = false
    @State private var session: FamilyRepeatSession?
    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var matches: Bool {
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                    if matches {
                        if failure || family.shelfError {
                            Text(copy.templateOffline).font(IumrahType.body)
                            Button(copy.refresh) {
                                family.reloadSavedPackages()
                                failure = false
                            }.buttonStyle(IumrahSecondaryButtonStyle())
                        } else if family.savedPackages.isEmpty {
                            Text(copy.templateMissing).font(IumrahType.body).iumrahCard()
                        }
                        ForEach(family.savedPackages) { entry in
                            FamilySavedPackageCard(entry: entry, repeatPackage: {
                                guard matches, scene == .active, entry.canRepeat,
                                      family.savedPackages.contains(entry) else { return }
                                IumrahHaptics.selection()
                                session = FamilyRepeatSession(template: entry.template)
                            }, remove: { removal = entry.id })
                        }
                        Button { dismiss() } label: {
                            Label(copy.templateCatalogue, systemImage: "shippingbox")
                        }.buttonStyle(IumrahSecondaryButtonStyle())
                    }
                }
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(copy.templateTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel(L10n.text("close", settings.language))
                }
            }
        }
        .privacySensitive()
        .opacity(scene == .active ? 1 : 0)
        .fullScreenCover(item: $session) { value in
            FamilyRepeatFlow(template: value.template).id(value.id)
        }
        .onAppear { family.reloadSavedPackages() }
        .onChange(of: account.iumrahID) { _, _ in session = nil; dismiss() }
        .confirmationDialog(copy.templateRemove,
                            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                            titleVisibility: .visible, presenting: removal) { id in
            Button(copy.templateRemove, role: .destructive) {
                guard matches else { return }
                do {
                    try family.deletePackage(id)
                    IumrahHaptics.success()
                } catch { failure = true; IumrahHaptics.error() }
            }
            Button(L10n.text("cancel", settings.language), role: .cancel) {}
        } message: { _ in Text(copy.templateDeleteNote) }
    }
}

private struct FamilySavedPackageCard: View {
    let entry: FamilySavedPackage
    let repeatPackage: () -> Void
    let remove: () -> Void
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var expanded = false
    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var package: FamilyPackageTemplate { entry.template }
    private var route: String? {
        guard package.route.count == 3 else { return nil }
        return package.route[0] + " → " + package.route[1]
    }
    private var headline: String {
        if let route { return route }
        if let name = package.hotels.first?.name { return name }
        if let flight = package.flights.first, let name = flight.airline ?? flight.number { return name }
        return services.first ?? copy.templateDetail
    }
    private var services: [String] {
        var labels = (package.transfers + package.extras).compactMap { copy.summaryService($0) }
        if let guide = package.guide {
            labels.append(FamilyRight.guide.title(settings.language) + " · " + (guide ? copy.included : copy.notIncluded))
        }
        return labels
    }
    private var preview: String {
        var parts: [String] = []
        if let nights = package.nights { parts.append(copy.templateDuration + " · " + String(nights)) }
        if let hotel = package.hotels.first, route != nil { parts.append(hotel.name) }
        if parts.isEmpty, let name = services.first, name != headline { parts.append(name) }
        return parts.joined(separator: "   ·   ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            HStack(alignment: .top, spacing: IumrahFoundation.Space.xs) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    if let route {
                        Text(verbatim: route).font(IumrahType.sectionTitle)
                            .environment(\.layoutDirection, .leftToRight)
                    } else {
                        Text(verbatim: headline).font(IumrahType.cardTitle)
                    }
                    if !preview.isEmpty { Text(verbatim: preview).font(IumrahType.secondary).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Menu {
                    Button(role: .destructive, action: remove) {
                        Label(copy.templateRemove, systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(width: 44, height: 44)
                        .background(Color.iumrahRaisedBackground, in: Circle())
                }.accessibilityLabel(copy.menu)
            }
            DisclosureGroup(isExpanded: $expanded) {
                details.padding(.top, IumrahFoundation.Space.xs)
            } label: {
                Text(copy.templateDetail).font(IumrahType.body.weight(.medium)).frame(minHeight: 44)
            }.tint(.primary)
            if entry.canRepeat {
                Text(copy.templateHelp).font(IumrahType.secondary).foregroundStyle(.secondary)
                Button(copy.newUmrahAction, action: repeatPackage)
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("family.saved.repeat")
            } else {
                Text(copy.templateViewOnly).font(IumrahType.secondary).foregroundStyle(.secondary)
            }
        }
        .iumrahCard()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            if package.route.count == 3 {
                Label(copy.summaryReturnAirport + " · " + package.route[2], systemImage: "airplane.departure")
            }
            ForEach(package.flights, id: \.direction) { leg in
                let key = leg.direction == "outbound" ? "booking_outbound_flight" : "booking_return_flight"
                let line = [L10n.text(key, settings.language), leg.airline, leg.number]
                    .compactMap { $0 }.joined(separator: " · ")
                Label(line, systemImage: "airplane")
                if let origin = leg.origin, let destination = leg.destination {
                    Text(verbatim: origin + " → " + destination).environment(\.layoutDirection, .leftToRight)
                }
            }
            ForEach(package.hotels, id: \.city) { hotel in
                let city = L10n.text(hotel.city == "makkah" ? "city_makkah" : "city_madinah", settings.language)
                let count = hotel.nights.map { " · " + copy.templateDuration + " " + String($0) } ?? ""
                Label(city + " · " + hotel.name + count, systemImage: "bed.double")
            }
            ForEach(services, id: \.self) { service in Label(service, systemImage: "checkmark") }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(IumrahType.body).fixedSize(horizontal: false, vertical: true)
    }
}
