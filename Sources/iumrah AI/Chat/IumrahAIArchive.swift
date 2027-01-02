#if IUMRAH_AI_PILOT
import SwiftUI

struct AIHistoryToggle: View {
    let copy: IumrahAICopy
    @Binding var saved: Bool
    var body: some View {
        Toggle(isOn: $saved) {
            VStack(alignment: .leading, spacing: 5) {
                Text(copy.saveLocal).font(.body.weight(.medium))
                Text(saved ? copy.saveDetail : copy.memoryOnly)
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("iumrah.ai.history.save")
        .frame(minHeight: 44)
    }
}

@MainActor
struct IumrahAIArchive: View {
    @ObservedObject var store: IumrahAIStore
    let copy: IumrahAICopy
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var search = ""
    @State private var matches: Set<String>?
    @State private var prompt: Prompt?
    @State private var renameID: String?
    @State private var proposedName = ""
    @State private var titleRevision = 0

    private var allowedName: String? {
        guard let clean = AIDialog.validatedTitle(proposedName),
              !CompanionPrivacy08.blocked(CompanionPrivacy08.normalized(clean)) else { return nil }
        return clean
    }
    private func startRename(_ item: AIDialog) {
        proposedName = item.customTitle ?? ""
        renameID = item.id
    }

    private enum Prompt { case remove(String), erase, disable, leave }

    private var title: String {
        switch prompt {
        case .remove: return copy.remove
        case .erase: return copy.clearAll
        case .disable: return copy.disableSave
        case .leave: return copy.leave
        case nil: return ""
        }
    }
    private var phrase: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var shown: [AIDialog] {
        guard !phrase.isEmpty else { return store.dialogs }
        guard let matches else { return [] }
        return store.dialogs.filter { matches.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        store.newDialog()
                        dismiss()
                    } label: {
                        Label(copy.newChat, systemImage: "square.and.pencil")
                            .font(.body.weight(.semibold)).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("iumrah.ai.history.new")
                }
                Section {
                    if shown.isEmpty && !phrase.isEmpty {
                        if matches == nil { ProgressView() }
                        else { Text(copy.noChats).foregroundStyle(.secondary) }
                    }
                    ForEach(shown, id: \.id) { item in row(item) }
                }
                Section {
                    AIHistoryToggle(copy: copy, saved: Binding(
                        get: { store.historyEnabled },
                        set: { on in
                            if on { store.setHistoryEnabled(true) }
                            else { prompt = .disable }
                        }))
                    Button(copy.clearAll, systemImage: "trash", role: .destructive) { prompt = .erase }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("iumrah.ai.history.clear")
                    Button(copy.leave, systemImage: "iphone.slash", role: .destructive) { prompt = .leave }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("iumrah.ai.history.leave")
                }
            }
            .navigationTitle(copy.history)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: copy.searchHistory)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(copy.doneLabel) { dismiss() }.accessibilityIdentifier("iumrah.ai.history.done")
                }
            }
            .task(id: [phrase, store.generatingDialogID ?? "", String(titleRevision)]) { await filter(phrase) }
            .alert(copy.renameChat, isPresented: Binding(
                get: { renameID != nil }, set: { if !$0 { renameID = nil } }
            ), presenting: renameID) { id in
                TextField(copy.chatTitle, text: $proposedName)
                    .accessibilityIdentifier("iumrah.ai.history.name")
                Button(copy.doneLabel) {
                    guard let allowedName else { return }
                    store.renameDialog(id, to: allowedName)
                    titleRevision &+= 1
                }.disabled(allowedName == nil)
                Button(copy.cancelPlan, role: .cancel) {}
            }
            .confirmationDialog(title, isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }),
                                titleVisibility: .visible, presenting: prompt) { request in
                switch request {
                case .remove(let id):
                    Button(copy.remove, role: .destructive) { store.deleteDialog(id) }
                case .erase:
                    Button(copy.clearAll, role: .destructive) { store.reset(); dismiss() }
                case .disable:
                    Button(copy.turnOff, role: .destructive) { store.setHistoryEnabled(false) }
                case .leave:
                    Button(copy.leave, role: .destructive) { store.clearSession(); dismiss() }
                }
            }
        }
        .tint(.primary)
        .privacySensitive()
        .opacity(phase == .active && store.paired ? 1 : 0)
    }

    private func displayTitle(_ item: AIDialog) -> String {
        if let title = item.customTitle { return title }
        let raw = item.turns.first?.question ?? item.draft
        guard raw.utf8.count <= 6000, !raw.isEmpty,
              item.turns.first?.error != "private_input",
              !CompanionPrivacy08.blocked(CompanionPrivacy08.normalized(raw))
        else { return copy.newChat }
        let value = item.title
        return value.isEmpty ? copy.newChat : value
    }
    private func row(_ item: AIDialog) -> some View {
        let current = item.id == store.dialog.id
        let running = item.id == store.generatingDialogID
        return Button {
            store.selectDialog(item.id)
            dismiss()
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: displayTitle(item))
                        .font(.body.weight(current ? .semibold : .regular))
                        .multilineTextAlignment(.leading).lineLimit(2)
                    HStack(spacing: 8) {
                        if !item.draft.isEmpty { Text(copy.draftLabel).fontWeight(.medium) }
                        Text(item.updatedAt, style: .relative)
                    }.font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if running { ProgressView().accessibilityLabel(copy.thinking) }
                if current { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .padding(.vertical, 6).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("iumrah.ai.history.item." + item.id)
        .contextMenu {
            Button(copy.renameChat, systemImage: "pencil") { startRename(item) }
            deleteButton(item.id)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button(copy.renameChat, systemImage: "pencil") { startRename(item) }
        }
        .accessibilityAction(named: Text(copy.renameChat)) { startRename(item) }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { deleteButton(item.id) }
        .accessibilityAction(named: Text(copy.remove)) { prompt = .remove(item.id) }
    }

    private func deleteButton(_ id: String) -> some View {
        Button(copy.remove, systemImage: "trash", role: .destructive) { prompt = .remove(id) }
    }

    private func filter(_ query: String) async {
        matches = nil
        guard !query.isEmpty else { return }
        do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        let snapshot = store.dialogs
        let task = Task.detached(priority: .userInitiated) { () -> Set<String> in
            var ids: Set<String> = []
            for item in snapshot {
                guard !Task.isCancelled else { break }
                if item.customTitle?.localizedStandardContains(query) == true ||
                   item.draft.localizedStandardContains(query) || item.turns.contains(where: {
                    $0.question.localizedStandardContains(query) || $0.text.localizedStandardContains(query)
                    || $0.hotels?.contains(where: { $0.name.localizedStandardContains(query) }) == true
                }) { ids.insert(item.id) }
            }
            return ids
        }
        let result = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        if !Task.isCancelled && query == phrase { matches = result }
    }
}
#endif
