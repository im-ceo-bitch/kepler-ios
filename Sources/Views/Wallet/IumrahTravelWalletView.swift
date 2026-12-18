import SwiftUI
import UIKit
import PDFKit
import LocalAuthentication
import PassKit

/// Global archive entry: no synthetic booking and no new tab. Each selection
/// re-enters the same protected wallet with a scoped booking identifier.
struct IumrahWalletTripsView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                let trips = bookings.journeySessions(accountToken: account.bearerToken).filter { $0.journeyCandidate.status.phase != nil }
                if trips.isEmpty { Text("Нет доступных поездок с документами.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(trips) { trip in
                    NavigationLink { IumrahTravelWalletScreen(bookingID: trip.id) } label: {
                        IumrahStoredTripSummaryCard(session: trip, language: settings.language)
                    }.buttonStyle(.plain)
                }
            }.padding(IumrahDesign.pagePadding)
        }.navigationTitle("Документы путешествий").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
}

/// One operational entry point for all published documents. The preview shell
/// never constructs this view. Authorization comes from the account + booking.
struct IumrahTravelWalletScreen: View {
    let bookingID: String
    var initialDocumentID: String? = nil
    var initialKind: IumrahWalletKind? = nil
    var body: some View {
        ScrollView {
            IumrahTravelWalletPanel(bookingID: bookingID, initialDocumentID: initialDocumentID, initialKind: initialKind)
                .padding(IumrahDesign.pagePadding).padding(.bottom, 30)
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .navigationTitle("Документы поездки").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
}

struct IumrahTravelWalletPanel: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let bookingID: String
    var initialDocumentID: String? = nil
    var initialKind: IumrahWalletKind? = nil
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.iumrahTabIsActive) private var activeTab
    @State private var grant: String?
    @State private var authentication = UUID()
    @State private var authContext: LAContext?
    @State private var catalogue: IumrahWalletCatalogue?
    @State private var saved: Set<String> = []
    @ObservedObject private var connectivity = IumrahConnectivityMonitor.shared
    @State private var member: Int? = nil
    @State private var kindFilter: IumrahWalletKind?
    @State private var busy = false
    @State private var stale = true
    @State private var notice: String?
    @State private var original: IumrahWalletOriginal?
    @State private var pass: PKPass?
    @State private var showPass = false
    @State private var initialOpened = false
    @State private var operation = UUID()
    private let service = IumrahAccountService()

    private var session: StoredBookingSession? {
        guard bookings.journeyMachine.previewPhase == nil else { return nil }
        return bookings.journeySessions(accountToken: account.bearerToken).first { $0.id == bookingID && $0.journeyCandidate.status.phase != nil }
    }
    private var scope: String? {
        guard let session, let id = account.iumrahID, !id.isEmpty, account.isAuthenticated else { return nil }
        return IumrahTravelWalletVault.scope(account: id, booking: session.id)
    }
    private var credential: String? {
        guard let scope, let token = account.bearerToken, let session else { return nil }
        // In-memory only; never a persisted path or preference.
        return scope + "|" + token + "|" + session.accessToken
    }
    private var unlocked: Bool { grant != nil && grant == credential && scenePhase == .active && activeTab }
    private var ordered: [IumrahWalletDocument] {
        let resolved = session?.journeyCandidate.status.phase == .travel ? bookings.currentTravelContext(id: bookingID)?.stage : nil
        let event = session?.journeyCandidate.status.phase == .travel ? resolved.map { $0 == .checkIn ? "check_in" : $0.rawValue } : bookings.itineraries[bookingID]?.first(where: { $0.executionState == "in_progress" })?.kind
        let upcoming = [session?.outboundFlight, session?.inboundFlight].compactMap { $0 }.contains { (0...86400).contains($0.departureAt.timeIntervalSinceNow) }
        return IumrahWalletPolicy.order(catalogue?.documents ?? [], event: event, upcomingFlight: upcoming)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if scope == nil {
                if session != nil && !account.isAuthenticated { IumrahBookingAccessCard(bookingID: bookingID) }
                else { Text("Документы недоступны для текущего аккаунта.").iumrahLiveInformationCard() }
            } else if !unlocked {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "lock.shield").font(.largeTitle)
                    Text("Защищённый кошелёк").font(.system(.title2, design: .default, weight: .bold))
                    Text("Подтвердите доступ с помощью Face ID, Touch ID или кода устройства. Сохранённые документы можно открыть без интернета.").font(.subheadline).foregroundStyle(.secondary)
                    Button("Разблокировать") { Task { await unlock() } }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(authContext != nil || scenePhase != .active)
                    if let notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
                }.iumrahLiveInformationCard()
            } else {
                walletContent
            }
        }
        .onChange(of: unlocked) { _, value in if value { kindFilter = initialKind } }
        .onChange(of: credential) { _, _ in lock() }
        .onChange(of: scenePhase) { _, value in if value == .background { lock() } }
        .onChange(of: connectivity.status) { _, value in if value == .online && unlocked && stale && !busy { Task { await refresh() } } }
        .onChange(of: activeTab) { _, value in if !value { lock() } }
        .sheet(item: $original) { value in
            if unlocked { IumrahWalletOriginalViewer(original: value, bookingID: bookingID) }
            else { Text("Кошелёк заблокирован.") }
        }
        .sheet(isPresented: $showPass, onDismiss: { pass = nil }) {
            if unlocked, let pass { IumrahAddPassesView(pass: pass, isPresented: $showPass) }
        }
        .task(id: unlocked) {
            guard unlocked else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
                guard unlocked, !Task.isCancelled else { break }
                if !busy && connectivity.status == .online { await refresh() }
            }
        }
        .privacySensitive()
        .accessibilityIdentifier("iumrah.travelWallet")
    }
    private var walletContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(IumrahFlightCopy.text(settings.language, "Документы", "Documents", "Hujjatlar", "Ҳужжатлар")).font(IumrahType.sectionTitle)
                Spacer(minLength: 8)
                IumrahGlassIconButton(systemName: "lock", size: 44, accessibilityLabel: IumrahFlightCopy.text(settings.language, "Закрыть доступ", "Lock wallet", "Hamyonni qulflash", "Ҳамённи қулфлаш")) { lock() }
            }
            if let session {
                IumrahTripWalletEntry(session: session, profile: account.account, language: settings.language, onOpenDocuments: { kind in kindFilter = kind; member = nil })
                if !IumrahJourneyFlight.all(session).isEmpty {
                    NavigationLink { IumrahAdaptiveFlightDetails(session: session) } label: { Text("Подробнее о рейсах") }.buttonStyle(IumrahSecondaryButtonStyle())
                    NavigationLink { IumrahAirportBoardScreen(bookingID: session.id) } label: { Text("Табло аэропорта поездки") }.buttonStyle(IumrahSecondaryButtonStyle())
                }
                if PKPassLibrary.isPassLibraryAvailable(), let id = account.iumrahID, !id.isEmpty {
                    IumrahAddToWalletButton { Task { await addPass() } }.frame(height: 46).disabled(busy)
                }
            }
            if let catalogue {
                Text("Опубликовано документов: \(catalogue.documents.count)").font(.system(.headline, design: .default))
                Text("Последняя синхронизация: \(catalogue.syncedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                if stale { Text("Показана сохранённая версия. Без связи с сервером нельзя проверить, не изменился ли документ.").font(.footnote).foregroundStyle(.secondary) }
                offlinePanel(catalogue)
                if !catalogue.members.isEmpty {
                    Text("Документы семьи").font(.system(.title2, design: .default, weight: .bold))
                    Picker("Паломник", selection: $member) {
                        Text("Все паломники").tag(Int?.none)
                        ForEach(catalogue.members) { person in Text(person.name).tag(Optional(person.position)) }
                    }.pickerStyle(.menu)
                    ForEach(catalogue.members.filter { member == nil || member == $0.position }) { person in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(person.name).font(.headline)
                                Text(person.passportAttached ? "Паспорт прикреплён" : "Паспорт не прикреплён").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }.iumrahLiveInformationCard()
                    }
                    NavigationLink { IumrahBookingPassportsView(bookingID: bookingID) } label: { Text("Открыть паспорта") }.buttonStyle(IumrahSecondaryButtonStyle())
                    if member != nil { Text("Здесь только документы, связанные сервером с выбранным паломником. Общие и нераспределённые документы доступны в разделе «Все паломники».").font(.footnote).foregroundStyle(.secondary) }
                }
                if let kindFilter {
                    Text(kindFilter.title).font(.headline)
                    Button("Показать все категории") { self.kindFilter = nil }.buttonStyle(IumrahSecondaryButtonStyle())
                }
                let visible = ordered.filter { IumrahWalletPolicy.visible($0, member: member) && (kindFilter == nil || $0.kind == kindFilter || (kindFilter == .ticket && $0.kind == .boardingPass)) }
                if visible.isEmpty { Text("Нет опубликованных документов для этого выбора.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(grouped(visible), id: \.kind) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.kind.title).font(.system(.title3, design: .default, weight: .bold))
                        ForEach(group.documents) { doc in documentRow(doc) }
                    }
                }
            } else {
                Text(busy ? "Проверяем опубликованные документы…" : "Документы пока не удалось загрузить.").font(.subheadline).foregroundStyle(.secondary)
            }
            if let notice { Text(notice).font(.footnote).foregroundStyle(.secondary) }
            if busy { ProgressView().frame(maxWidth: .infinity) }
            Button("Обновить документы") { Task { await refresh() } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
        }
    }
    private struct Grouped { let kind: IumrahWalletKind; let documents: [IumrahWalletDocument] }
    private func grouped(_ documents: [IumrahWalletDocument]) -> [Grouped] {
        var kinds: [IumrahWalletKind] = []
        for doc in documents where !kinds.contains(doc.kind) { kinds.append(doc.kind) }
        return kinds.map { kind in Grouped(kind: kind, documents: documents.filter { $0.kind == kind }) }
    }
    private func offlinePanel(_ value: IumrahWalletCatalogue) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Доступ без интернета").font(.system(.headline, design: .default))
            Text("На устройстве: \(saved.count) из \(value.documents.count)").font(.subheadline)
            if !value.documents.isEmpty { ProgressView(value: Double(saved.count), total: Double(value.documents.count)).tint(.primary) }
            Button("Скачать все документы") { Task { await downloadAll() } }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(busy || value.documents.isEmpty || connectivity.status == .offline)
            if !saved.isEmpty { Button("Удалить офлайн-копии") { removeCopies() }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy) }
            Text("Копии зашифрованы и удаляются при выходе из аккаунта. Экспортированные вами файлы находятся вне защиты кошелька.").font(.footnote).foregroundStyle(.secondary)
        }.iumrahLiveInformationCard()
    }
    private func documentRow(_ doc: IumrahWalletDocument) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            IumrahTravelRow(title: doc.title, subtitle: doc.kind.title,
                symbol: "doc.text", navigates: false)
            if let reference = doc.reference, !reference.isEmpty { Text("Код: \(reference)").font(.caption.monospaced()).foregroundStyle(.secondary) }
            if doc.positions.isEmpty { Text("Общий документ или принадлежность не указана").font(.caption).foregroundStyle(.secondary) }
            else { Text(doc.positions.compactMap { pos in catalogue?.members.first(where: { $0.position == pos })?.name }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
            Label(saved.contains(doc.id) ? "Сохранён на устройстве" : "Требуется загрузка",
                systemImage: saved.contains(doc.id) ? "checkmark.circle" : "arrow.down.circle")
                .font(IumrahType.caption).foregroundStyle(.secondary)
            Button("Открыть оригинал") { Task { await open(doc) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy || (stale && !saved.contains(doc.id)))
        }.iumrahLiveInformationCard()
    }
    private func lock() {
        authentication = UUID(); authContext?.invalidate(); authContext = nil
        operation = UUID(); grant = nil; catalogue = nil; saved = []; member = nil; kindFilter = nil
        original = nil; showPass = false; pass = nil; notice = nil; stale = true; busy = false; initialOpened = false
    }
    @MainActor private func unlock() async {
        guard authContext == nil, let credential, scenePhase == .active else { return }
        let context = LAContext(); context.localizedCancelTitle = "Отмена"
        let attempt = UUID(); authentication = attempt; authContext = context
        defer { if authentication == attempt { authContext = nil } }
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            notice = "Включите код-пароль устройства для доступа к документам."; return
        }
        do {
            guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открыть документы вашей умры"), authentication == attempt, self.credential == credential, !Task.isCancelled else { return }
            grant = credential
            if let scope { catalogue = try? IumrahTravelWalletVault.catalogue(scope: scope); updateSaved(scope) }
            if catalogue == nil || connectivity.status == .online { await refresh() }
            if !initialOpened, let id = initialDocumentID, let doc = catalogue?.documents.first(where: { $0.id == id }), unlocked {
                initialOpened = true; await open(doc)
            }
        } catch { if authentication == attempt { notice = "Доступ не подтверждён. Попробуйте ещё раз." } }
    }
    private func updateSaved(_ scope: String) {
        saved = Set((catalogue?.documents ?? []).filter { IumrahTravelWalletVault.contains($0, scope: scope) }.map(\.id))
    }
    private func valid(_ generation: UUID, _ credential: String) -> Bool { !Task.isCancelled && operation == generation && grant == credential && self.credential == credential && scenePhase != .background }
    private func denied(_ error: Error) -> Bool {
        switch error {
        case APIError.status(let code), APIError.server(let code, _): return [401,403,404,410].contains(code)
        default: return false
        }
    }
    private func handle(_ error: Error, scope: String) {
        if denied(error) {
            IumrahTravelWalletVault.revoke(scope: scope); catalogue = nil; saved = []; original = nil
            notice = "Сервер больше не подтверждает доступ к документам."
        } else { notice = "Не удалось обновить документы. Проверьте подключение и повторите попытку." }
        stale = true
    }
    private func makeCatalogue(_ response: IumrahCheckoutResponse) -> IumrahWalletCatalogue {
        let requirements = Dictionary((response.documentRequirements ?? []).compactMap { value -> (String, Int)? in
            guard let pos = value.travelerPosition, pos > 0 else { return nil }; return (value.key, pos)
        }, uniquingKeysWith: { a, b in a == b ? a : -1 })
        let members = Dictionary(response.travelers.filter { $0.position > 0 }.map { value in
            let name = [value.firstName, value.lastName].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: " ")
            return (value.position, IumrahWalletMember(position: value.position, name: name.isEmpty ? "Паломник №\(value.position)" : name, passportAttached: value.hasPassport))
        }, uniquingKeysWith: { first, _ in first }).values.sorted { $0.position < $1.position }
        let positions = Set(members.map(\.position))
        var docs = response.documents.compactMap { doc -> IumrahWalletDocument? in
            guard !doc.id.isEmpty, IumrahWalletPolicy.isPublished(doc.publicationStatus), AppConfig.apiURL(doc.url) != nil else { return nil }
            let kind = IumrahWalletKind(server: doc.documentKind)
            return .init(id: "doc:" + doc.id, kind: kind, title: doc.title.isEmpty ? kind.title : doc.title, path: doc.url, contentType: doc.contentType, revision: doc.createdAt, slots: doc.slots ?? [], positions: IumrahWalletPolicy.positions(slots: doc.slots ?? [], requirements: requirements).filter { positions.contains($0) }, reference: doc.bookingReference)
        }
        docs += response.receipts.compactMap { receipt -> IumrahWalletDocument? in
            guard !receipt.id.isEmpty, let path = receipt.url, AppConfig.apiURL(path) != nil else { return nil }
            return .init(id: "receipt:" + receipt.id, kind: .receipt, title: "Чек оплаты · " + String(receipt.createdAt.prefix(10)), path: path, contentType: receipt.contentType ?? "", revision: receipt.createdAt + "|" + receipt.reviewStatus, slots: [], positions: [], reference: nil)
        }
        return .init(documents: IumrahWalletPolicy.unique(docs), members: members, syncedAt: .now)
    }
    @MainActor private func refresh() async {
        guard !busy, let scope, let credential, grant == credential else { return }
        let generation = UUID(); operation = generation; busy = true; notice = nil
        defer { if operation == generation { busy = false } }
        do {
            let response = try await bookings.loadCheckout(id: bookingID, token: account.bearerToken, force: true)
            guard valid(generation, credential) else { return }
            guard response.ok, IumrahSeamlessBookingPolicy.sameIdentity(account.iumrahID, response.iumrahID), IumrahJourneyBookingStatus(response.status).phase != nil else { throw APIError.status(403) }
            let value = makeCatalogue(response)
            // Update memory only after committing the authoritative catalogue.
            do { try IumrahTravelWalletVault.replaceCatalogue(value, scope: scope) }
            catch {
                // A failed disk commit must never keep a revoked publication visible.
                IumrahTravelWalletVault.revoke(scope: scope); catalogue = nil; saved = []; original = nil
                throw error
            }
            if let original, catalogue?.documents.first(where: { $0.id == original.id }) != value.documents.first(where: { $0.id == original.id }) { self.original = nil }
            catalogue = value; stale = false; updateSaved(scope)
            if let member, !value.members.contains(where: { $0.position == member }) { self.member = nil }
        } catch { if valid(generation, credential) { handle(error, scope: scope) } }
    }
    private func validated(_ data: Data) throws -> String {
        guard let ext = IumrahWalletPolicy.fileExtension(data) else { throw IumrahTravelWalletVault.Failure.invalidFile }
        if ext == "pdf" { guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 || pdf.isLocked else { throw IumrahTravelWalletVault.Failure.invalidFile } }
        else { guard UIImage(data: data) != nil else { throw IumrahTravelWalletVault.Failure.invalidFile } }
        return ext
    }
    @MainActor private func fetch(_ doc: IumrahWalletDocument, scope: String, credential: String, generation: UUID) async throws -> Data {
        guard valid(generation, credential), let token = account.bearerToken, catalogue?.documents.contains(doc) == true else { throw CancellationError() }
        let bytes = try await service.walletMedia(path: doc.path, token: token)
        guard valid(generation, credential), catalogue?.documents.contains(doc) == true else { throw CancellationError() }
        _ = try validated(bytes)
        try IumrahTravelWalletVault.save(bytes, document: doc, scope: scope)
        saved.insert(doc.id)
        return bytes
    }
    @MainActor private func open(_ doc: IumrahWalletDocument) async {
        guard unlocked, !busy, let scope, let credential else { return }
        let generation = UUID(); operation = generation; busy = true; notice = nil
        defer { if operation == generation { busy = false } }
        do {
            let data: Data
            if let cached = try? IumrahTravelWalletVault.original(doc, scope: scope), (try? validated(cached)) != nil { data = cached }
            else { saved.remove(doc.id); guard !stale else { notice = "Сначала обновите документы через интернет."; return }; data = try await fetch(doc, scope: scope, credential: credential, generation: generation) }
            guard valid(generation, credential) else { return }
            original = .init(id: doc.id, title: doc.title, data: data, ext: try validated(data), kind: doc.kind)
        } catch { if valid(generation, credential) { handle(error, scope: scope) } }
    }
    @MainActor private func downloadAll() async {
        guard unlocked, !busy else { return }
        await refresh()
        guard unlocked, !busy, !stale, let scope, let credential, let catalogue else { return }
        let generation = UUID(); operation = generation; busy = true; notice = nil
        defer { if operation == generation { busy = false } }
        for doc in catalogue.documents {
            guard valid(generation, credential) else { return }
            do { _ = try await fetch(doc, scope: scope, credential: credential, generation: generation) }
            catch { if valid(generation, credential) { handle(error, scope: scope) }; return }
        }
        notice = "Все доступные документы сохранены."
    }
    private func removeCopies() {
        guard unlocked, let scope else { return }
        do { try IumrahTravelWalletVault.removeOriginals(scope: scope); updateSaved(scope); notice = "Офлайн-копии удалены." }
        catch { updateSaved(scope); notice = "Не удалось удалить все копии." }
    }
    @MainActor private func addPass() async {
        guard unlocked, !busy, let credential else { return }
        let generation = UUID(); operation = generation; busy = true
        defer { if operation == generation { busy = false } }
        do {
            let data = try await account.walletPassData()
            guard valid(generation, credential) else { return }
            pass = try PKPass(data: data); showPass = true
        } catch { if valid(generation, credential) { notice = "Не удалось получить подписанный пропуск Apple Wallet. Проверьте подключение и доступность сервиса." } }
    }
}

private struct IumrahWalletOriginal: Identifiable {
    let id: String; let title: String; let data: Data; let ext: String; let kind: IumrahWalletKind
}
private struct IumrahWalletOriginalViewer: View {
    let original: IumrahWalletOriginal
    let bookingID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var export: URL?
    @State private var sharing = false
    @State private var message: String?
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if scenePhase == .active {
                    if original.ext == "pdf" { IumrahWalletPDF(data: original.data) }
                    else if let image = UIImage(data: original.data) {
                        ScrollView([.vertical, .horizontal]) { Image(uiImage: image).resizable().scaledToFit().frame(minWidth: 280) }
                    }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    Button("Поделиться или сохранить") { prepareExport() }.buttonStyle(IumrahPrimaryButtonStyle()).padding(.horizontal)
                    if original.kind == .ticket || original.kind == .boardingPass {
                        NavigationLink { IumrahAirportBoardScreen(bookingID: bookingID) } label: { Text("Табло аэропорта поездки") }.buttonStyle(IumrahSecondaryButtonStyle()).padding(.horizontal)
                    }
                    Text("Экспортированная копия не защищена кошельком.").font(.caption).foregroundStyle(.secondary).padding(.horizontal)
                } else { Color.iumrahPageBackground }
            }
            .navigationTitle(original.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(isPresented: $sharing, onDismiss: cleanup) { if let export { IumrahWalletShare(url: export) } }
        }
        .onChange(of: scenePhase) { _, value in if value == .background { cleanup(); dismiss() } }
        .onDisappear { cleanup() }
        .privacySensitive()
    }
    private func prepareExport() {
        cleanup()
        do {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("IumrahWalletExport-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            let url = root.appendingPathComponent("iumrah-document.\(original.ext)")
            export = url
            try original.data.write(to: url, options: [.atomic, .completeFileProtection])
            sharing = true; message = nil
        } catch { cleanup(); message = "Не удалось подготовить файл." }
    }
    private func cleanup() { if let export { try? FileManager.default.removeItem(at: export.deletingLastPathComponent()) }; export = nil; sharing = false }
}
private struct IumrahWalletPDF: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView(); view.autoScales = true; view.displayMode = .singlePageContinuous; view.document = PDFDocument(data: data); return view
    }
    func updateUIView(_ uiView: PDFView, context: Context) {}
}
private struct IumrahWalletShare: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
