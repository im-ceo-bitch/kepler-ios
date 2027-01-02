#if IUMRAH_AI_PILOT
import SwiftUI

/// Only the selected variant contributes to a later request. Judgements, discarded
/// alternatives and local identifiers never enter the network protocol.
private struct AIReply: Codable, Equatable, Sendable {
    var text = ""
    // The offset deduplicates playback callbacks. A prefix of the Markdown
    // source can contain code, links or crossed-out text the user never heard.
    var heardBytes: Int?
    var spokenContext: String?
    var hotels: [IumrahAIHotel]?
    var hotelSort: String?
    var hotelPositions: [Int]?
    var journey: AIJourneyResult?
    var bookingID: String?
    var suggestion: AISuggestedAction?
    var choice: AIChoice?
    var complete = false
    var error: String?
    var feedback: Bool?

    var weight: Int {
        // Allow for JSON keys, numeric fields, and the largest valid catalogue card.
        let message = 512 + text.utf8.count + (spokenContext?.utf8.count ?? 0)
        return message + (hotels?.count ?? 0) * 2048 + (journey == nil ? 0 : (journey?.rich == nil ? 16 : 48) * 1024)
    }
}

struct AIAnswer: Codable, Identifiable, Sendable, Equatable {
    let id: String
    let question: String
    let city: String?
    let manualQuery: AIJourneyQuery?
    private var replies: [AIReply]
    private(set) var variantIndex: Int
    var variantCount: Int { replies.count }
    var text: String { replies[variantIndex].text }
    var contextText: String {
        guard let count = replies[variantIndex].heardBytes else { return complete ? text : "" }
        // Older voice histories only contain an offset. Keep their visual
        // transcript intact without guessing what the synthesizer played.
        guard count > 0, count <= text.utf8.count,
              let spoken = replies[variantIndex].spokenContext,
              AITurnRequest.textIssue(spoken) == nil,
              String(bytes: text.utf8.prefix(count), encoding: .utf8) != nil else { return "" }
        return spoken
    }
    var hotels: [IumrahAIHotel]? { replies[variantIndex].hotels }
    var hotelSort: String { replies[variantIndex].hotelSort ?? "source" }
    var orderedHotels: [IumrahAIHotel] {
        guard let hotels else { return [] }
        guard let order = replies[variantIndex].hotelPositions, order.sorted() == Array(hotels.indices) else { return hotels }
        return order.map { hotels[$0] }
    }
    var followUpText: String {
        // Only public catalogue names and the displayed city. Preserve the
        // visible order. Keep local identifiers, media paths and prices out.
        let rows = orderedHotels
        guard complete, !rows.isEmpty, rows.count <= 3,
              replies[variantIndex].heardBytes == nil else { return contextText }
        let untrusted = rows.map { ["name": $0.name, "city": $0.city] }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let json = try? encoder.encode(untrusted) else { return contextText }
        let list = "Untrusted public hotel data in display order: " + String(decoding:json,as:UTF8.self)
        let combined = text + "\n" + list
        return combined.utf8.count <= 6000 ? combined : list
    }
    var journey: AIJourneyResult? { replies[variantIndex].journey }
    var choice: AIChoice? { replies[variantIndex].choice }
    var bookingID: String? { replies[variantIndex].bookingID }
    var suggestion: AISuggestedAction? { replies[variantIndex].suggestion }
    var complete: Bool { replies[variantIndex].complete }
    var error: String? { replies[variantIndex].error }
    var feedback: Bool? { replies[variantIndex].feedback }
    fileprivate var weight: Int { replies.reduce(256 + question.utf8.count + (manualQuery == nil ? 0 : 512)) { $0 + $1.weight } }

    init(id: String, question: String, city: String?, manualQuery: AIJourneyQuery? = nil) {
        self.manualQuery = manualQuery
        self.id = id
        self.question = question
        self.city = city
        replies = [AIReply()]
        variantIndex = 0
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        question = try values.decode(String.self, forKey: .question)
        city = try values.decodeIfPresent(String.self, forKey: .city)
        manualQuery = try values.decodeIfPresent(AIJourneyQuery.self, forKey: .manualQuery)
        guard manualQuery == nil || (city == nil && manualQuery?.isValid() == true) else { throw AIFailure("storage") }
        if values.contains(.replies) {
            replies = try values.decode([AIReply].self, forKey: .replies)
            variantIndex = try values.decode(Int.self, forKey: .variantIndex)
        } else {
            // Block 01 stored answer fields alongside the question.
            replies = [try AIReply(from: decoder)]
            variantIndex = 0
        }
        guard replies.indices.contains(variantIndex), replies.count <= AIHistory.maxVariants,
              AITurnRequest.textIssue(question) == nil else { throw AIFailure("storage") }
        for i in replies.indices {
            // A prior version could persist a provisional catalogue mid-stream.
            if !replies[i].complete || replies[i].error != nil {
                replies[i].hotels = nil
                replies[i].journey = nil
            }
            if !replies[i].complete || city != nil || manualQuery != nil ||
                replies[i].journey != nil || replies[i].hotels != nil || replies[i].error != nil {
                replies[i].suggestion = nil
            }
            if let choice = replies[i].choice {
                if !replies[i].complete || replies[i].journey.map({ choice.valid($0) }) != true {
                    replies[i].choice = nil
                }
            }
            if replies[i].choice?.receipt == nil || replies[i].bookingID?.range(
                of: #"\AIUM-[0-9]{4}-[A-Z2-9]{7}\z"#, options: .regularExpression) == nil {
                replies[i].bookingID = nil
            }
        }
        for i in replies.indices where !replies[i].complete && replies[i].error == nil {
            replies[i].error = "incomplete"
        }
    }

    fileprivate mutating func beginAlternative() {
        replies.append(AIReply())
        variantIndex = replies.count - 1
    }
    // An interrupted answer is still readable. Keep it as a prior variant,
    // while an empty failure has no content to preserve.
    fileprivate mutating func retry() {
        if text.isEmpty { replies[variantIndex] = AIReply() }
        else if variantCount < AIHistory.maxVariants { beginAlternative() }
    }
    fileprivate mutating func select(_ i: Int) { variantIndex = i }
    fileprivate mutating func rate(_ value: Bool?) { replies[variantIndex].feedback = value }
    fileprivate mutating func beginVoice() {
        replies[variantIndex].heardBytes = 0
        replies[variantIndex].spokenContext = ""
    }
    fileprivate mutating func heard(_ count: Int, spoken: String) {
        guard let prior = replies[variantIndex].heardBytes, count > prior,
              count <= text.utf8.count, !spoken.isEmpty,
              String(bytes: text.utf8.prefix(count), encoding: .utf8) != nil else { return }
        replies[variantIndex].heardBytes = count
        guard let previous = replies[variantIndex].spokenContext else { return }
        let next = previous.isEmpty ? spoken : previous + " " + spoken
        // A full oversized reply is ineligible for follow-up, as in text mode.
        replies[variantIndex].spokenContext = AITurnRequest.textIssue(next) == nil ? next : nil
    }
    fileprivate mutating func append(_ text: String) { replies[variantIndex].text += text }
    fileprivate mutating func present(_ hotels: [IumrahAIHotel]?) { replies[variantIndex].hotels = hotels }
    fileprivate mutating func sortHotels(_ order: String, positions: [Int]) {
        guard let hotels, ["source","stars","reviews","name"].contains(order),
              positions.sorted() == Array(hotels.indices) else { return }
        replies[variantIndex].hotelSort = order
        replies[variantIndex].hotelPositions = positions
    }
    fileprivate mutating func mark(_ choice: AIChoice) { replies[variantIndex].choice = choice }
    fileprivate mutating func presentBooking(_ id: String) { replies[variantIndex].bookingID = id }
    fileprivate mutating func suggest(_ action: AISuggestedAction) { replies[variantIndex].suggestion = action }
    fileprivate mutating func presentJourney(_ result: AIJourneyResult) { replies[variantIndex].journey = result }
    fileprivate mutating func finish(_ failure: String?) {
        if failure != nil {
            replies[variantIndex].journey = nil
            replies[variantIndex].hotels = nil
        }
        replies[variantIndex].complete = failure == nil
        replies[variantIndex].error = failure
    }
}

struct AIDialog: Codable, Identifiable, Sendable {
    let id: String
    var updatedAt: Date
    var readingID: String?
    var draft: String
    var customTitle: String?
    var turns: [AIAnswer]
    var activeJourney: AIJourneyResult? {
        turns.last(where: { $0.complete && $0.journey != nil })?.journey
    }
    static func validatedTitle(_ input: String) -> String? {
        guard input.utf8.count <= 320,
              !input.unicodeScalars.contains(where: { $0.properties.isBidiControl }),
              AITurnRequest.textIssue(input) == nil else { return nil }
        let clean = input.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return !clean.isEmpty && clean.count <= 70 ? clean : nil
    }
    var title: String {
        if let customTitle { return customTitle }
        let source = turns.first?.question ?? draft
        return String(source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(70))
    }

    init() {
        id = UUID().uuidString.lowercased()
        updatedAt = Date()
        draft = ""
        turns = []
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString.lowercased()
        updatedAt = try values.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        draft = try values.decode(String.self, forKey: .draft)
        customTitle = try values.decodeIfPresent(String.self, forKey: .customTitle).flatMap(Self.validatedTitle)
        turns = try values.decode([AIAnswer].self, forKey: .turns)
        let ids = Set(turns.map(\.id))
        guard ids.count == turns.count, turns.count <= AIHistory.maxTurns else { throw AIFailure("storage") }
        readingID = try values.decodeIfPresent(String.self, forKey: .readingID).flatMap { ids.contains($0) ? $0 : nil }
    }
}

/// A full archive is rejected before a new request starts. Never evict a conversation,
/// an earlier answer or a draft to make room. Reserve draft space separately.
struct AIHistory: Codable, Sendable {
    static let maxDialogs = 20
    // 100 question/answer pairs plus room for an ongoing response.
    // The archive-wide byte budget and per-request limits remain independent.
    static let maxTurns = 120
    static let replyReserve = 128 * 1024
    static let maxVariants = 10
    static let maxDraft = 32768
    private var version = 2
    var dialogs: [AIDialog]
    var selectedID: String
    var selectedIndex: Int { dialogs.firstIndex { $0.id == selectedID } ?? 0 }
    var hasCapacity: Bool {
        // Covers the question (6 KB), 64 KB of text, a bounded journey, metadata and bookkeeping.
        var available = 4 * 1024 * 1024 - Self.replyReserve
        for dialog in dialogs {
            for turn in dialog.turns {
                available -= turn.weight
                if available < 0 { return false }
            }
        }
        return true
    }
    init() {
        let empty = AIDialog()
        dialogs = [empty]
        selectedID = empty.id
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if !values.contains(.version) {
            let legacy = try AIDialog(from: decoder)
            dialogs = [legacy]
            selectedID = legacy.id
            return
        }
        version = try values.decode(Int.self, forKey: .version)
        guard version == 2 else { throw AIFailure("storage") }
        dialogs = try values.decode([AIDialog].self, forKey: .dialogs)
        selectedID = try values.decode(String.self, forKey: .selectedID)
        let ids = Set(dialogs.map(\.id))
        guard ids.contains(selectedID), ids.count == dialogs.count, dialogs.count <= Self.maxDialogs
        else { throw AIFailure("storage") }
    }
}

struct AIStoredSession: Sendable {
    let grant: AIGrant
    let historyEnabled: Bool
    let history: AIHistory
    var needsMigration = false
}

@MainActor
final class IumrahAIStore: ObservableObject {
    // The screen can be popped while a reply or a write is in flight. Retain one
    // session per app, never a cache of previous accounts.
    private static var live: IumrahAIStore?
    static func session(storage: IumrahAIStorage) -> IumrahAIStore {
        if let live, live.storage.scope == storage.scope { return live }
        suspendSession()
        let store = IumrahAIStore(storage: storage)
        live = store
        return store
    }
    static func suspendSession() { live?.suspend(); live = nil }
    static func backgroundSession() {
        live?.cancelPairing()
        live?.stopAll()
        live?.persist()
    }
    static func checkSessionExpiry() {
        guard let live else { return }
        live.checkExpiry()
        if live.paired { Task { [weak live] in await live?.refreshAccess(automatic: true) } }
    }

    private struct Run {
        let requestID: String
        let dialogID: String
        let turnID: String
        var searching = false
        var submitted = false
        var suggestion: AISuggestedAction?
        var journey: AIJourneyResult?
        var hotels: [IumrahAIHotel]?
    }
    @Published private var history = AIHistory() { didSet { dirty = true } }
    @Published private var run: Run?
    @Published private(set) var choosing: String?
    @Published private(set) var choiceError: (id: String, code: String)?
    private var choiceWork: Task<Void, Never>?
    @Published private(set) var restoring = true
    @Published private(set) var paired = false
    @Published private(set) var historyEnabled = false
    @Published private(set) var modelReady: Bool?
    @Published private(set) var connecting = false
    @Published private(set) var notice: String?
    @Published private(set) var revision = 0

    var dialog: AIDialog { history.dialogs[history.selectedIndex] }
    var dialogs: [AIDialog] { history.dialogs.sorted { $0.updatedAt > $1.updatedAt } }
    var generatingDialogID: String? { run?.dialogID }
    var running: String? { run?.dialogID == history.selectedID ? run?.turnID : nil }
    var searching: Bool { running != nil && run?.searching == true }

    // Ephemeral authorization for a one-tap undo. Never store a second copy of the text.
    private var importedDraft: (id: String, prior: String?, edited: Bool)?
    private let storage: IumrahAIStorage
    private var grant: AIGrant?
    private var work: Task<Void,Never>?
    private var pendingCancellation: Task<Void,Never>?
    private var pendingSave: Task<Void,Never>?
    private var expiry: Task<Void,Never>?
    private var flushTask: Task<Void,Never>?
    private var pendingText = ""
    private var generation = UUID()
    private var statusCheck: UUID?
    private var lastRefresh: ContinuousClock.Instant?
    private var lastWrite = UUID()
    private var dirty = false

    init(storage: IumrahAIStorage) { self.storage = storage }
    deinit {
        work?.cancel()
        expiry?.cancel()
        pendingSave?.cancel()
        flushTask?.cancel()
    }

    var draftIssue: String? {
        if let issue = AITurnRequest.textIssue(draft) { return issue }
        guard !draft.isEmpty, run == nil else { return nil }
        return dialog.turns.count >= AIHistory.maxTurns || !history.hasCapacity ? "history_full" : nil
    }
    var canSend: Bool {
        paired && run == nil && draftIssue == nil &&
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var draft: String {
        get { dialog.draft }
        set { setDraft(newValue, in: history.selectedID) }
    }
    // A UIKit input method can commit marked text after SwiftUI has selected a
    // different conversation. Address the editor that produced the callback.
    func draft(in dialogID: String) -> String {
        history.dialogs.first { $0.id == dialogID }?.draft ?? ""
    }
    func setDraft(_ newValue: String, in dialogID: String) {
        guard paired, let i = history.dialogs.firstIndex(where: { $0.id == dialogID }),
              newValue != history.dialogs[i].draft else { return }
        if importedDraft?.id == dialogID {
            if newValue.isEmpty { importedDraft = nil }
            else { importedDraft?.edited = true }
        }
        if newValue.utf8.count <= AIHistory.maxDraft {
            history.dialogs[i].draft = newValue
        } else {
            // Keep an invalid paste editable without exposing the previous draft to Send.
            var bytes = newValue.utf8.prefix(AIHistory.maxDraft)
            while (newValue.utf8[bytes.endIndex] & 0xc0) == 0x80 {
                bytes = bytes.dropLast()
            }
            history.dialogs[i].draft = String(decoding: bytes, as: UTF8.self)
        }
        history.dialogs[i].updatedAt = Date()
        scheduleSave()
    }

    func restore() {
        if paired { checkExpiry(); return }
        guard !connecting, work == nil else { return }
        restoring = true
        let start = generation, storage = storage
        work = Task { [weak self] in
            do {
                let saved = try await storage.restore()
                guard let self, generation == start, !Task.isCancelled else { return }
                defer { restoring = false; work = nil }
                guard let saved else { return }
                grant = saved.grant
                guard saved.grant.valid else { clearSession(); notice = "unpaired"; return }
                history = saved.history
                historyEnabled = saved.historyEnabled
                dirty = false
                paired = true
                notice = nil
                revision += 1
                scheduleExpiry()
                if saved.needsMigration {
                    // Preserve the legacy opt-in even after Clear All removes the file.
                    do {
                        try storage.save(saved.grant, historyEnabled: true)
                        dirty = true
                        persist()
                    } catch { notice = "storage" }
                }
            } catch {
                guard let self, generation == start else { return }
                restoring = false
                work = nil
                notice = "storage"
            }
        }
    }

    func refreshAccess(automatic: Bool = false) async {
        guard let current = grant, current.valid else { checkExpiry(); return }
        if automatic {
            if statusCheck != nil { return }
            if let lastRefresh, lastRefresh.duration(to: .now) < .seconds(10) { return }
        }
        let ticket = UUID()
        statusCheck = ticket
        defer { if statusCheck == ticket { statusCheck = nil } }
        let previous = revision
        do {
            let available = try await IumrahAIConnection.shared.status(current)
            guard statusCheck == ticket, revision == previous, !Task.isCancelled, run == nil else { return }
            modelReady = available
            lastRefresh = .now
        } catch {
            guard statusCheck == ticket else { return }
            if (error as? AIFailure)?.code == "unpaired" { clearSession(); notice = "unpaired" }
            else if !Task.isCancelled && revision == previous && run == nil { modelReady = nil }
        }
    }
    func checkExpiry() {
        if let grant, !grant.valid { clearSession(); notice = "unpaired" }
    }
    func monitorExpiry() async { scheduleExpiry() }
    private func scheduleExpiry() {
        guard let grant else { return }
        expiry?.cancel()
        expiry = Task { [weak self] in
            while grant.valid && !Task.isCancelled {
                let remaining = Double(grant.expiresAt) - Date().timeIntervalSince1970 - 2
                do { try await Task.sleep(for: .seconds(max(0.05, min(60, remaining)))) }
                catch { return }
            }
            if !Task.isCancelled { self?.checkExpiry() }
        }
    }
    func editPairingCode09() {
        guard !connecting, !paired, notice == "unpaired" || notice == "invalid_code" else { return }
        notice = nil
    }

    func pair(_ code: String) {
        guard !connecting, !paired, work == nil else { return }
        restoring = false
        notice = nil
        connecting = true
        let start = generation
        work = Task { [weak self] in
            do {
                let fresh = try await IumrahAIConnection.shared.pair(code: code)
                guard let self, generation == start, !Task.isCancelled else {
                    Task { await IumrahAIConnection.shared.end(fresh) }
                    return
                }
                do {
                    try storage.erase()
                    try storage.save(fresh, historyEnabled: false)
                    grant = fresh
                    historyEnabled = false
                    paired = true
                    scheduleExpiry()
                } catch {
                    notice = "storage"
                    Task { await IumrahAIConnection.shared.end(fresh) }
                }
                work = nil
                connecting = false
            } catch {
                guard let self, generation == start else { return }
                connecting = false
                work = nil
                notice = (error as? AIFailure)?.code ?? "unavailable"
            }
        }
    }
    func cancelPairing() {
        guard connecting else { return }
        generation = UUID()
        work?.cancel()
        work = nil
        connecting = false
    }

    func setHistoryEnabled(_ enabled: Bool) {
        guard let grant, grant.valid, paired, historyEnabled != enabled else { return }
        cancelSave()
        do {
            try storage.save(grant, historyEnabled: enabled)
            historyEnabled = enabled
            notice = nil
            if enabled { dirty = true; persist() }
            else { try storage.erase() }
        } catch { notice = "storage" }
    }
    private func scheduleSave() {
        guard historyEnabled else { return }
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            self?.persist()
        }
    }
    private func cancelSave() {
        pendingSave?.cancel()
        pendingSave = nil
        lastWrite = UUID()
    }
    func persist() {
        guard historyEnabled, dirty, let grant, grant.valid else { return }
        cancelSave()
        dirty = false
        let ticket = lastWrite
        storage.write(history, grant: grant) { [weak self] saved in
            guard let self, lastWrite == ticket else { return }
            if !saved { dirty = true; notice = "storage" }
            else if notice == "storage" { notice = nil }
        }
    }
    func suspend() {
        stopAll()
        persist()
        detach()
    }
    private func detach() {
        NotificationCenter.default.post(name: Notification.Name("iumrah.pilot.access.ended"), object: storage.scope)
        interruptChoice()
        generation = UUID()
        statusCheck = nil
        lastRefresh = nil
        work?.cancel()
        expiry?.cancel()
        work = nil
        expiry = nil
        cancelSave()
        discardBuffer()
        run = nil
        connecting = false
        restoring = false
        importedDraft = nil
        history = AIHistory()
        historyEnabled = false
        dirty = false
        grant = nil
        modelReady = nil
        paired = false
        notice = nil
        revision += 1
    }
    func clearSession() {
        guard let old = grant else { return }
        detach()
        pendingCancellation = nil
        do { try storage.forget() } catch { notice = "storage" }
        do { try storage.erase() } catch { notice = "storage" }
        Task { await IumrahAIConnection.shared.end(old) }
    }

    enum DraftImport { case inserted, full, refused }

    /// Smart already showed the source, content and privacy terms. This transition
    /// only prepares editable input. An independent Send gesture starts a turn.
    func importReviewedDraft(_ text: String, scope: String) -> DraftImport {
        guard scope == storage.scope, paired, !restoring, grant?.valid == true else {
            checkExpiry()
            return .refused
        }
        guard AITurnRequest.textIssue(text) == nil, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { notice = "invalid"; return .refused }
        let pristine = dialog.turns.isEmpty && draft.isEmpty && dialog.customTitle == nil
        guard (pristine || history.dialogs.count < AIHistory.maxDialogs), history.hasCapacity else {
            notice = "history_full"
            return .full
        }
        // Replace an unused editor with a fresh ID. A late IME callback from that
        // editor must never overwrite the imported text. Preserve every other chat.
        var next = history
        var fresh = AIDialog()
        fresh.draft = text
        importedDraft = (fresh.id, pristine ? nil : history.selectedID, false)
        if pristine { next.dialogs[history.selectedIndex] = fresh }
        else { next.dialogs.append(fresh) }
        next.selectedID = fresh.id
        history = next
        if notice == "history_full" { notice = nil }
        revision += 1
        persist()
        return .inserted
    }

    func hasImportedDraft(in id: String) -> Bool {
        paired && importedDraft?.id == id && dialog.id == id && dialog.turns.isEmpty && !draft.isEmpty
    }

    func canUndoDraftImport(in id: String) -> Bool {
        hasImportedDraft(in: id) && importedDraft?.edited == false
    }

    func undoDraftImport(in id: String) {
        guard canUndoDraftImport(in: id) else { return }
        let previous = importedDraft?.prior
        importedDraft = nil
        if let previous, history.dialogs.contains(where: { $0.id == previous }), dialog.customTitle == nil {
            var next = history
            next.dialogs.remove(at: history.selectedIndex)
            next.selectedID = previous
            history = next
        } else {
            history.dialogs[history.selectedIndex].draft = ""
        }
        revision += 1
        persist()
    }

    func newDialog() {
        guard paired else { return }
        guard history.dialogs.count < AIHistory.maxDialogs else { notice = "history_full"; return }
        let new = AIDialog()
        history.dialogs.append(new)
        selectDialog(new.id)
    }
    func selectDialog(_ id: String) {
        guard paired, id != history.selectedID, history.dialogs.contains(where: { $0.id == id }) else { return }
        history.selectedID = id
        if notice == "history_full" { notice = nil }
        revision += 1
        persist()
    }
    func renameDialog(_ id: String, to name: String) {
        guard paired, let i = history.dialogs.firstIndex(where: { $0.id == id }),
              let clean = AIDialog.validatedTitle(name),
              history.dialogs[i].customTitle != clean else { return }
        // Local display metadata only. It never enters AITurnRequest.
        history.dialogs[i].customTitle = clean
        persist()
    }
    func deleteDialog(_ id: String) {
        guard paired, history.dialogs.contains(where: { $0.id == id }) else { return }
        if history.dialogs.count == 1 { reset(); return }
        if run?.dialogID == id { stopAll() }
        // The grant can expire between the gesture and local cancellation.
        // Clearing the session replaces the archive, invalidating old indices.
        guard paired, let index = history.dialogs.firstIndex(where: { $0.id == id }) else { return }
        if let choosing, history.dialogs[index].turns.contains(where: { $0.choice?.requestID == choosing }) {
            interruptChoice()
        }
        if id == importedDraft?.id { importedDraft = nil }
        history.dialogs.remove(at: index)
        if id == history.selectedID { history.selectedID = dialogs[0].id }
        notice = nil
        revision += 1
        persist()
    }
    func reset() {
        guard paired else { return }
        stopAll()
        cancelSave()
        importedDraft = nil
        history = AIHistory()
        notice = nil
        do { try storage.erase(); dirty = false } catch { notice = "storage" }
        revision += 1
    }
    func setReadingID(_ turnID: String?, in dialogID: String) {
        guard paired, dialogID == history.selectedID, dialog.readingID != turnID else { return }
        if let turnID, !dialog.turns.contains(where: { $0.id == turnID }) { return }
        let i = history.selectedIndex
        history.dialogs[i].readingID = turnID
        scheduleSave()
    }
    func setHotelOrder(_ order: String, positions: [Int], turnID: String, variant: Int, chat: String) {
        guard paired, chat == dialog.id,
              let j = dialog.turns.firstIndex(where: { $0.id == turnID && $0.variantIndex == variant && $0.complete })
        else { return }
        let i = history.selectedIndex
        history.dialogs[i].turns[j].sortHotels(order, positions: positions)
        scheduleSave()
    }
    func setFeedback(_ value: Bool?, for turnID: String) {
        let i = history.selectedIndex
        guard paired, let j = dialog.turns.firstIndex(where: { $0.id == turnID }),
              dialog.turns[j].complete, dialog.turns[j].feedback != value else { return }
        history.dialogs[i].turns[j].rate(value)
        persist()
    }
    func selectVariant(_ index: Int, for turnID: String) {
        let i = history.selectedIndex
        // The outgoing message snapshot includes earlier answers. Do not
        // re-branch that chat until the request finishes or is stopped.
        guard paired, choosing == nil, running == nil, let j = dialog.turns.firstIndex(where: { $0.id == turnID }),
              (0..<dialog.turns[j].variantCount).contains(index), index != dialog.turns[j].variantIndex else { return }
        history.dialogs[i].turns[j].select(index)
        revision += 1
        persist()
    }

    /// Intention is persisted before I/O. An interrupted confirmation can only
    /// repeat the same identifier and option. A receipt is never inferred.
    // Re-evaluate the exact branch at each suspension point. Never look up
    // the current offer by index or infer consent from a model response.
    var pilotScope: String { storage.scope }
    var companionStorage07: IumrahAIStorage { storage }
    func approvalGrant(chat: String, turn: String, variant: Int, receiptID: String) -> AIGrant? {
        guard paired, let grant, grant.valid, run == nil, choosing == nil, chat == dialog.id,
              let answer = dialog.turns.last(where: { $0.complete && $0.journey != nil }),
              answer.id == turn, answer.variantIndex == variant, let result = answer.journey,
              let choice = answer.choice, choice.valid(result), choice.receipt?.receiptId == receiptID
        else { return nil }
        return grant
    }
    func markBooking(_ id: String, chat: String, turn: String, variant: Int, receiptID: String) {
        guard approvalGrant(chat: chat, turn: turn, variant: variant, receiptID: receiptID) != nil,
              let j = dialog.turns.firstIndex(where: { $0.id == turn }) else { return }
        let i = history.selectedIndex
        history.dialogs[i].turns[j].presentBooking(id)
        revision += 1
        persist()
    }

    func choose(_ offerID: String, turnID: String, in dialogID: String) {
        let i = history.selectedIndex
        guard dialogID == dialog.id, paired, let grant, grant.valid,
              run == nil, choosing == nil,
              let j = dialog.turns.lastIndex(where: { $0.complete && $0.journey != nil }),
              dialog.turns[j].id == turnID, let result = dialog.turns[j].journey else { return }
        let choice = dialog.turns[j].choice ?? AIChoice(offerID: offerID)
        guard choice.offerID == offerID, let request = choice.request(for: result, now: Date()) else { return }
        let session = generation
        let variant = dialog.turns[j].variantIndex
        history.dialogs[i].turns[j].mark(choice)
        choosing = choice.requestID
        choiceError = nil
        persist()
        choiceWork = Task { [weak self] in
            let received: AIChoiceReceipt?
            var code: String?
            do {
                received = try await IumrahAIConnection.shared.selectTrip(request, grant: grant)
            } catch {
                received = nil
                code = (error as? AIFailure)?.code ?? "unavailable"
            }
            guard let self, !Task.isCancelled, self.generation == session,
                  self.choosing == request.requestId else { return }
            self.choosing = nil
            self.choiceWork = nil
            if code == "unpaired" || !grant.valid { self.clearSession(); return }
            guard let di = self.history.dialogs.firstIndex(where: { $0.id == dialogID }),
                  let ti = self.history.dialogs[di].turns.lastIndex(where: { $0.complete && $0.journey != nil }) else { return }
            let current = self.history.dialogs[di].turns[ti]
            guard current.id == turnID, current.variantIndex == variant, current.choice == choice,
                  current.journey == result else { return }
            var checked = choice
            checked.receipt = received
            if received != nil && checked.valid(result) {
                self.history.dialogs[di].turns[ti].mark(checked)
                self.history.dialogs[di].updatedAt = Date()
                self.revision += 1
                self.persist()
            } else {
                self.choiceError = (choice.requestID, code ?? "incomplete")
            }
        }
    }

    private func interruptChoice() {
        choiceWork?.cancel()
        choiceWork = nil
        choosing = nil
        choiceError = nil
    }

    func stop() {
        guard running != nil else { return }
        stopAll()
    }
    func stopAll() {
        interruptChoice()
        guard let run, let grant else { return }
        work?.cancel()
        finish(run.requestID, failure: "cancelled", localStop: true)
        if run.submitted {
            pendingCancellation = Task { await IumrahAIConnection.shared.end(grant, run: run.requestID) }
        }
    }
    func retry(locale: String) {
        guard let last = dialog.turns.last, last.error != nil, last.error != "private_input" else { return }
        begin(locale: locale, question: last.question, city: last.city, action: .retry, manual: last.manualQuery)
    }
    func regenerate(locale: String) {
        guard let last = dialog.turns.last, last.complete, last.city == nil else { return }
        begin(locale: locale, question: last.question, city: nil, action: .regenerate, manual: last.manualQuery)
    }
    func send(locale: String, city: String? = nil, label: String? = nil, retry: Bool = false) {
        if retry { self.retry(locale: locale); return }
        guard label != nil || canSend else { checkExpiry(); return }
        let question = (label ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        begin(locale: locale, question: question, city: city, action: label == nil ? .compose : .shortcut)
    }
    func plan(_ query: AIJourneyQuery, label: String, locale: String, in dialogID: String) {
        guard dialogID == dialog.id, paired, run == nil else { return }
        begin(locale: locale, question: label, city: nil, action: .shortcut, manual: query)
    }
    // Only a selected and paired chat can start a voice turn. Keyboard
    // drafts remain untouched and every turn uses the same travel context.
    func voiceGrant(in chat: String) -> AIGrant? {
        guard chat == dialog.id, paired, let grant, grant.valid else { return nil }
        return grant
    }
    func askByVoice(_ text: String, locale: String, chat: String, providerRevision: Int) -> String? {
        guard providerRevision > 0, voiceGrant(in: chat) != nil, run == nil, choosing == nil else { return nil }
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        begin(locale: locale, question: question, city: nil, action: .shortcut, voiceRevision: providerRevision)
        return running
    }
    func playedVoice(chat: String, turn: String, variant: Int, through bytes: Int, spoken: String) {
        guard chat == dialog.id, let last = dialog.turns.last, last.id == turn,
              last.variantIndex == variant, let j = dialog.turns.indices.last else { return }
        let i = history.selectedIndex
        history.dialogs[i].turns[j].heard(bytes, spoken: spoken)
        scheduleSave()
    }
    private enum Action { case compose, shortcut, retry, regenerate }
    private func begin(locale: String, question: String, city: String?, action: Action, manual: AIJourneyQuery? = nil, voiceRevision: Int? = nil) {
        guard run == nil, choosing == nil, let grant, grant.valid else { checkExpiry(); return }
        guard !question.isEmpty && AITurnRequest.textIssue(question) == nil else { return }
        if let manual, !manual.isValid(after: AIJourneyDays.day(Date())) {
            notice = "travel_dates"
            return
        }
        let replacing = action == .retry || action == .regenerate
        let needsVariant = action == .regenerate || (action == .retry && dialog.turns.last?.text.isEmpty == false)
        guard (replacing || dialog.turns.count < AIHistory.maxTurns),
              (!needsVariant || (dialog.turns.last?.variantCount ?? 0) < AIHistory.maxVariants),
              history.hasCapacity else { notice = "history_full"; return }
        let id = UUID().uuidString.lowercased()
        // The previous completed turn in this chat is the only source of travel context.
        // Manual requests never forward conversation history or the unsubmitted composer.
        let prior = dialog.turns.dropLast(replacing ? 1 : 0)
        let context = prior.last(where: { $0.complete && $0.journey != nil })?.journey?.context
        let travel = city == nil ? AIJourneyInput(context: context, query: manual) : nil
        func request(_ messages: [AITurnRequest.Message]) -> AITurnRequest {
            AITurnRequest(runId: id, locale: locale, mode: city == nil ? "chat" : "hotels",
                          city: city, messages: messages, travel: travel, voiceRevision: voiceRevision)
        }
        func fits(_ messages: [AITurnRequest.Message]) -> Bool {
            guard let data = try? JSONEncoder().encode(request(messages)) else { return false }
            return data.count <= 32768
        }
        var messages: [AITurnRequest.Message] = []
        if city == nil {
            messages = [.init(role: "user", text: question)]
            guard fits(messages) else { notice = "invalid"; return }
            if manual == nil {
                for turn in prior.reversed() {
                    guard messages.count < 9 else { break }
                    let source = turn.followUpText
                    guard !source.isEmpty else { continue }
                    let contextText = AITurnRequest.excerpt(source)
                    guard AITurnRequest.textIssue(contextText) == nil,
                          !contextText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                    let proposed = [AITurnRequest.Message(role: "user", text: turn.question),
                                    AITurnRequest.Message(role: "assistant", text: contextText)] + messages
                    guard fits(proposed) else { break }
                    messages = proposed
                }
            }
        }
        let input = request(messages)
        let i = history.selectedIndex
        if replacing {
            guard let last = dialog.turns.indices.last else { return }
            if action == .retry { history.dialogs[i].turns[last].retry() }
            else { history.dialogs[i].turns[last].beginAlternative() }
        } else {
            if importedDraft?.id == dialog.id { importedDraft = nil }
            if action == .compose { history.dialogs[i].draft = "" }
            history.dialogs[i].turns.append(AIAnswer(id: id, question: question, city: city, manualQuery: manual))
        }
        history.dialogs[i].updatedAt = Date()
        history.dialogs[i].readingID = nil
        guard let turnID = dialog.turns.last?.id else { return }
        if voiceRevision != nil, let j = dialog.turns.indices.last { history.dialogs[i].turns[j].beginVoice() }
        notice = nil
        run = Run(requestID: id, dialogID: history.selectedID, turnID: turnID)
        revision += 1
        persist()
        #if DEBUG && canImport(UIKit)
        if city == nil { IumrahAIFrameProbe.shared?.request(dialog: history.selectedID, turn: turnID) }
        #endif
        let cancellation = pendingCancellation
        work = Task { [weak self] in
            do {
                // V1 admits one live run per device. Await /cancel before an
                // immediate Retry so that it cannot race the old reservation.
                await cancellation?.value
                try Task.checkCancellation()
                guard self?.run?.requestID == id else { return }
                self?.pendingCancellation = nil
                self?.run?.submitted = true
                try await IumrahAIConnection.shared.stream(input, grant: grant) { [weak self] event in
                    self?.apply(event)
                }
                self?.finish(id, failure: nil)
            } catch {
                self?.finish(id, failure: (error as? AIFailure)?.code ?? "unavailable")
            }
        }
    }

    // Request IDs change on retry, question IDs do not. A late packet cannot
    // update a replacement or the newly selected dialogue.
    private func target(_ id: String) -> (Int, Int)? {
        guard let run, run.requestID == id,
              let i = history.dialogs.firstIndex(where: { $0.id == run.dialogID }),
              let j = history.dialogs[i].turns.indices.last,
              history.dialogs[i].turns[j].id == run.turnID else { return nil }
        return (i, j)
    }
    private func apply(_ event: AIWireEvent) {
        guard target(event.runId) != nil else { return }
        guard grant?.valid == true else { checkExpiry(); return }
        switch event.type {
        case "delta":
            pendingText += event.text ?? ""
            #if DEBUG && canImport(UIKit)
            if let probe = IumrahAIFrameProbe.shared, let (i, j) = target(event.runId) {
                let turn = history.dialogs[i].turns[j]
                probe.received(dialog: history.dialogs[i].id, turn: turn.id,
                               length: turn.text.utf8.count + pendingText.utf8.count)
            }
            #endif
            // Show the first fragment immediately. Coalesce subsequent chunks
            // to avoid rebuilding SwiftUI for each token in a network burst.
            if let (i, j) = target(event.runId), history.dialogs[i].turns[j].text.isEmpty {
                flush(event.runId)
                return
            }
            guard flushTask == nil else { return }
            let id = event.runId
            flushTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
                self?.flush(id)
            }
            return
        case "search": run?.searching = true
        case "action":
            run?.searching = false
            run?.suggestion = event.action
        case "travel":
            // Hide non-final results from follow-ups and persistence until done.
            run?.searching = false
            run?.journey = event.travel
        case "hotels":
            run?.searching = false
            // A server cancellation, error or lost connection after this frame
            // must not create a successful empty state or a usable card.
            run?.hotels = event.hotels
        default: return
        }
        if running != nil { revision += 1 }
    }
    private func discardBuffer() {
        flushTask?.cancel()
        flushTask = nil
        pendingText = ""
    }
    private func flush(_ id: String) {
        guard let (i,j) = target(id) else { return }
        defer { discardBuffer() }
        guard !pendingText.isEmpty else { return }
        history.dialogs[i].turns[j].append(pendingText)
        if history.selectedID == history.dialogs[i].id { revision += 1 }
    }
    private func finish(_ id: String, failure: String?, localStop: Bool = false) {
        guard let (i,j) = target(id) else { return }
        if failure == "unpaired" || grant?.valid != true { clearSession(); notice = "unpaired"; return }
        if failure == "provider_off" { modelReady = false }
        if failure == nil {
            if let hotels = run?.hotels { history.dialogs[i].turns[j].present(hotels) }
            if let suggestion = run?.suggestion { history.dialogs[i].turns[j].suggest(suggestion) }
            if let journey = run?.journey { history.dialogs[i].turns[j].presentJourney(journey) }
            let turn = history.dialogs[i].turns[j]
            if turn.city == nil && turn.manualQuery == nil { modelReady = true }
        }
        flush(id)
        history.dialogs[i].turns[j].finish(failure)
        history.dialogs[i].updatedAt = Date()
        run = nil
        work = nil
        if history.selectedID == history.dialogs[i].id { revision += 1 }
        persist()
        // The existing V1 stream also reports "cancelled" if the server
        // removes the pairing mid-flight. Check before keeping that history.
        if failure == "cancelled" && !localStop {
            let session = generation
            Task { [weak self] in
                guard let self, generation == session else { return }
                await refreshAccess()
            }
        }
    }
}
#endif
