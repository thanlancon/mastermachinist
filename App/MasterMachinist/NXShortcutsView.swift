import SwiftUI
import UniformTypeIdentifiers
import MachinistCore

// MARK: - Store

/// The NX Shortcuts list. Starts as the defaults in NXShortcuts.csv; after that the user's own copy
/// (edits, added, and deleted shortcuts) is kept as JSON in UserDefaults.
final class NXShortcutStore: ObservableObject {
    static let shared = NXShortcutStore()

    private static let key = "nxShortcuts.v1"

    @Published var shortcuts: [NXShortcut] {
        didSet { save() }
    }

    init() {
        let defaults = UserDefaults.standard
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetStore") {
            defaults.removeObject(forKey: Self.key)
        }
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([NXShortcut].self, from: data) {
            shortcuts = saved
        } else {
            shortcuts = Self.defaultShortcuts()
        }
    }

    /// A fresh copy of the defaults from NXShortcuts.csv in the app bundle.
    static func defaultShortcuts() -> [NXShortcut] {
        guard let url = Bundle.main.url(forResource: "NXShortcuts", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return (try? NXShortcutList.parse(text)) ?? []
    }

    func shortcut(id: UUID) -> NXShortcut? {
        shortcuts.first { $0.id == id }
    }

    /// Adds a new shortcut or replaces the one with the same id.
    func save(_ shortcut: NXShortcut) {
        if let index = shortcuts.firstIndex(where: { $0.id == shortcut.id }) {
            shortcuts[index] = shortcut
        } else if let last = shortcuts.lastIndex(where: { $0.groupTitle == shortcut.groupTitle }) {
            shortcuts.insert(shortcut, at: last + 1)
        } else {
            shortcuts.append(shortcut)
        }
    }

    func delete(id: UUID) {
        shortcuts.removeAll { $0.id == id }
    }

    func restoreDefaults() {
        shortcuts = Self.defaultShortcuts()
    }

    /// Replaces the list with a CSV file's shortcuts. Throws, and keeps the list, when the file cannot be read.
    @discardableResult
    func importCSV(_ data: Data) throws -> Int {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw NXShortcutError.noRows
        }
        let list = try NXShortcutList.parse(text)
        shortcuts = list
        return list.count
    }

    /// The list written to a temporary NXShortcuts.csv to share.
    func exportFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("NXShortcuts.csv")
        do {
            try Data(NXShortcutList.csv(shortcuts).utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(shortcuts) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

// MARK: - Key caps

/// Keys drawn as small key caps: Ctrl  Shift  A.
struct KeyCaps: View {
    let keys: String

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(NXShortcutList.keyParts(keys).enumerated()), id: \.offset) { _, part in
                Text(part)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(Theme.label)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.searchFill.opacity(0.6), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Theme.tertiary.opacity(0.6), lineWidth: 1))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys)
    }
}

/// One shortcut row: command on the left, key caps on the right.
struct NXShortcutRow: View {
    let shortcut: NXShortcut

    var body: some View {
        HStack(spacing: 12) {
            Text(shortcut.command)
                .foregroundStyle(Theme.label)
                .frame(maxWidth: .infinity, alignment: .leading)
            KeyCaps(keys: shortcut.keys)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - List

/// Library > NX Shortcuts: search, groups, + to add, tap to edit, swipe to delete, ⋯ for restore/import/share.
struct NXShortcutsView: View {
    @ObservedObject private var store = NXShortcutStore.shared
    @State private var query = ""
    @State private var editing: NXShortcut?
    @State private var adding = false
    @State private var confirmRestore = false
    @State private var importing = false
    @State private var pendingImport: Data?
    @State private var share: SharePayload?
    @State private var message: String?

    private var found: [NXShortcut] { NXShortcutList.search(store.shortcuts, query: query) }

    var body: some View {
        let groups = NXShortcutList.grouped(found)
        List {
            if store.shortcuts.isEmpty {
                ContentUnavailableView("No shortcuts", systemImage: "keyboard",
                                       description: Text("Add your own with +, or restore the default shortcuts from ⋯."))
            } else if groups.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            ForEach(groups, id: \.group) { group in
                Section {
                    ForEach(group.shortcuts) { shortcut in
                        Button {
                            editing = shortcut
                        } label: {
                            NXShortcutRow(shortcut: shortcut)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("nx-row-\(shortcut.command)")
                        .swipeActions {
                            Button("Delete", role: .destructive) { store.delete(id: shortcut.id) }
                        }
                    }
                } header: {
                    SectionTitle(group.group)
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search keys or commands")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle("NX Shortcuts")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                MoreMenu(identifier: "nx-more") {
                    Button("Restore default shortcuts", systemImage: "arrow.counterclockwise") { confirmRestore = true }
                    Button("Import CSV file", systemImage: "square.and.arrow.down") { importing = true }
                    Button("Share CSV file", systemImage: "square.and.arrow.up") {
                        if let url = store.exportFile() { share = SharePayload(url: url) }
                    }
                }
                Button {
                    adding = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add shortcut")
                .accessibilityIdentifier("nx-add")
            }
        }
        .sheet(item: $editing) { shortcut in
            NXShortcutEditor(original: shortcut, isNew: false)
        }
        .sheet(isPresented: $adding) {
            NXShortcutEditor(original: NXShortcut(group: lastGroupForNew, keys: "", command: ""), isNew: true)
        }
        .sheet(item: $share) { payload in
            ActivityView(items: [payload.url]) { share = nil }
        }
        .confirmationDialog("Restore the default shortcuts?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Restore defaults", role: .destructive) { store.restoreDefaults() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your changes, added shortcuts, and deletions are replaced by the list that came with the app. Share the CSV file first if you want to keep them.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            readImport(result)
        }
        .confirmationDialog("Replace your shortcuts with this file?", isPresented: Binding(
            get: { pendingImport != nil },
            set: { if !$0 { pendingImport = nil } }
        ), titleVisibility: .visible) {
            Button("Replace shortcuts", role: .destructive) { applyImport() }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            Text("The list is replaced by the file. Columns: Group, Keys, Command, Notes (Keys and Command are needed).")
        }
        .alert("NX Shortcuts", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    /// New shortcuts go in "My shortcuts" unless the user picks another group.
    private var lastGroupForNew: String { NXShortcut.defaultGroup }

    private func readImport(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                message = "Not imported. The file could not be read."
                return
            }
            _ = try NXShortcutList.parse(text)
            pendingImport = data
        } catch let error as NXShortcutError {
            message = "Not imported. \(error.description)"
        } catch {
            message = "Not imported. The file could not be read."
        }
    }

    private func applyImport() {
        guard let data = pendingImport else { return }
        pendingImport = nil
        do {
            let count = try store.importCSV(data)
            message = "Imported \(count) shortcuts."
        } catch let error as NXShortcutError {
            message = "Not imported. \(error.description)"
        } catch {
            message = "Not imported. The file could not be read."
        }
    }
}

// MARK: - Editor

/// Add or edit one shortcut: keys, command, group (pick one or type a new one), and notes.
struct NXShortcutEditor: View {
    let original: NXShortcut
    let isNew: Bool

    @ObservedObject private var store = NXShortcutStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var keys = ""
    @State private var command = ""
    @State private var group = ""
    @State private var newGroup = ""
    @State private var notes = ""
    @State private var loaded = false
    @State private var confirmDelete = false

    private static let newGroupTag = "\u{0}new-group"

    private var groups: [String] {
        var list = NXShortcutList.groups(store.shortcuts)
        if !list.contains(NXShortcut.defaultGroup) { list.append(NXShortcut.defaultGroup) }
        if !group.isEmpty, group != Self.newGroupTag, !list.contains(group) { list.append(group) }
        return list
    }

    private var chosenGroup: String {
        group == Self.newGroupTag ? newGroup.trimmingCharacters(in: .whitespacesAndNewlines) : group
    }

    private var draft: NXShortcut {
        NXShortcut(id: original.id,
                   group: chosenGroup,
                   keys: keys.trimmingCharacters(in: .whitespacesAndNewlines),
                   command: command.trimmingCharacters(in: .whitespacesAndNewlines),
                   notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var duplicates: [NXShortcut] {
        NXShortcutList.sameKeys(keys, in: store.shortcuts, except: original.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Keys") {
                        TextField("Ctrl+Shift+A", text: $keys)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("nx-keys")
                    }
                    if !keys.trimmingCharacters(in: .whitespaces).isEmpty {
                        HStack {
                            Spacer()
                            KeyCaps(keys: keys)
                        }
                    }
                    LabeledContent("Command") {
                        TextField("Required", text: $command)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("nx-command")
                    }
                    Picker("Group", selection: $group) {
                        ForEach(groups, id: \.self) { name in
                            Text(name).tag(name)
                        }
                        Text("New group…").tag(Self.newGroupTag)
                    }
                    .accessibilityIdentifier("nx-group")
                    if group == Self.newGroupTag {
                        LabeledContent("New group") {
                            TextField("Name", text: $newGroup)
                                .multilineTextAlignment(.trailing)
                                .accessibilityIdentifier("nx-new-group")
                        }
                    }
                } header: {
                    SectionTitle("Shortcut")
                } footer: {
                    if let other = duplicates.first {
                        Text("\(other.keys) is also used for \(other.command) (\(other.groupTitle)).")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Write keys with + between them, like Ctrl+Alt+M.")
                    }
                }
                Section {
                    TextField("Optional", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("nx-notes")
                } header: {
                    SectionTitle("Notes")
                }
                if !isNew {
                    Section {
                        Button("Delete Shortcut", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("nx-delete")
                    }
                }
            }
            .navigationTitle(isNew ? "New Shortcut" : "Edit Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.save(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!draft.isComplete)
                    .accessibilityIdentifier("nx-save")
                }
            }
            .confirmationDialog("Delete this shortcut?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.delete(id: original.id)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                keys = original.keys
                command = original.command
                group = original.groupTitle
                notes = original.notes
            }
        }
    }
}
