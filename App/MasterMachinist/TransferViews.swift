import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MachinistCore

// MARK: - Opening it

/// "Import tools" and "Export tools" in a list's ⋯ menu.
struct TransferMenuItems: View {
    let noun: String
    @Binding var importing: Bool
    @Binding var exporting: Bool

    var body: some View {
        Button("Import \(noun)", systemImage: "square.and.arrow.down") { importing = true }
        Button("Export \(noun)", systemImage: "square.and.arrow.up") { exporting = true }
    }
}

extension View {
    /// Adds the import and export screens. `focus` is the category that starts picked; nil starts with everything.
    func dataTransfer(_ focus: DataCategory?, importing: Binding<Bool>, exporting: Binding<Bool>) -> some View {
        modifier(DataTransferModifier(focus: focus, importing: importing, exporting: exporting))
    }

    /// Asks, then undoes the last import.
    func undoImport(isPresented: Binding<Bool>, onDone: @escaping () -> Void = {}) -> some View {
        modifier(UndoImportModifier(isPresented: isPresented, onDone: onDone))
    }

    /// Opens the iPhone's Files screen and hands over what was picked there.
    func pickFiles(isPresented: Binding<Bool>, onPick: @escaping ([PickedFile]) -> Void) -> some View {
        modifier(PickFilesModifier(isPresented: isPresented, onPick: onPick))
    }
}

private struct PickFilesModifier: ViewModifier {
    @Binding var isPresented: Bool
    let onPick: ([PickedFile]) -> Void

    /// UI tests cannot work Apple's Files screen, so they pass the files as JSON: {"MyTools.csv": "Type,Name…"}.
    private static var testFiles: [PickedFile]? {
        #if DEBUG
        guard let text = ProcessInfo.processInfo.environment["UITEST_IMPORT_FILES"],
              let files = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return nil }
        return files.sorted { $0.key < $1.key }.map { PickedFile(name: $0.key, data: Data($0.value.utf8)) }
        #else
        return nil
        #endif
    }

    func body(content: Content) -> some View {
        if let files = Self.testFiles {
            content.onChange(of: isPresented) { _, shown in
                guard shown else { return }
                isPresented = false
                onPick(files)
            }
        } else {
            content.fileImporter(isPresented: $isPresented, allowedContentTypes: [.json, .commaSeparatedText, .plainText, .text],
                                 allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result, !urls.isEmpty else { return }
                onPick(ImportSession.load(urls))
            }
        }
    }
}

private struct DataTransferModifier: ViewModifier {
    let focus: DataCategory?
    @Binding var importing: Bool
    @Binding var exporting: Bool
    @Environment(\.modelContext) private var context
    @State private var session: ImportSession?

    func body(content: Content) -> some View {
        content
            .pickFiles(isPresented: $importing) { files in
                // The Files screen has to finish closing before the next screen can open.
                DispatchQueue.main.async {
                    session = ImportSession(files: files, focus: focus, state: TransferStore.shared.state(in: context))
                }
            }
            .sheet(item: $session) { ImportView(session: $0) }
            .sheet(isPresented: $exporting) {
                ExportView(focus: focus, state: TransferStore.shared.state(in: context))
            }
    }
}

private struct UndoImportModifier: ViewModifier {
    @Binding var isPresented: Bool
    let onDone: () -> Void
    @Environment(\.modelContext) private var context
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Undo the last import?", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Undo import", role: .destructive) {
                    do {
                        try TransferStore.shared.undoLastImport(in: context)
                        onDone()
                    } catch {
                        failed = true
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                let names = (TransferStore.shared.undo?.categories ?? []).map(TransferStore.title).joined(separator: ", ")
                Text("\(names) go back to how they were before the import. Changes you made there since then are lost too.")
            }
            .alert("Not undone", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The old data could not be saved back. Try again.")
            }
    }
}

// MARK: - Shared rows

private enum Tick {
    case on, some, off

    var symbol: String {
        switch self {
        case .on: return "checkmark.circle.fill"
        case .some: return "minus.circle.fill"
        case .off: return "circle"
        }
    }

    var value: String {
        switch self {
        case .on: return "All picked"
        case .some: return "Some picked"
        case .off: return "Not picked"
        }
    }
}

private struct TickImage: View {
    let tick: Tick

    var body: some View {
        Image(systemName: tick.symbol)
            .font(.title3)
            .foregroundStyle(tick == .off ? Theme.tertiary : Theme.blue)
    }
}

/// A category: tap the circle for all of it, or the rest of the row to pick items inside.
private struct CategoryRow<Detail: View, Destination: View>: View {
    let category: DataCategory
    let tick: Tick
    let count: String
    let toggle: () -> Void
    @ViewBuilder var detail: Detail
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) {
                TickImage(tick: tick)
                    .frame(minWidth: 30, minHeight: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(TransferStore.title(category))
            .accessibilityValue(tick.value)
            .accessibilityIdentifier("pick-\(category.id)")
            NavigationLink(destination: destination) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TransferStore.title(category))
                        detail
                    }
                    Spacer(minLength: 8)
                    Text(count)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .accessibilityIdentifier("open-\(category.id)")
        }
    }
}

private struct ItemText: View {
    let item: TransferItem

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.subheadline)
                    .foregroundStyle(Theme.label)
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            if !item.trailing.isEmpty {
                Text(item.trailing)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondary)
            }
        }
    }
}

/// The wide blue button at the bottom of the import and export screens.
private struct BottomButton: View {
    let title: String
    let identifier: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!enabled)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.background)
        .accessibilityIdentifier(identifier)
    }
}

/// A heading with a blue button on its right, such as "End mills   Select 3".
private struct PickHeader: View {
    let title: String
    let button: String
    let action: () -> Void

    var body: some View {
        HStack {
            SectionTitle(title)
            Spacer()
            Button(button, action: action)
                .font(.footnote)
                .textCase(nil)
                .buttonStyle(.borderless)
                .accessibilityLabel("\(button), \(title)")
        }
    }
}

private func sections(_ items: [TransferItem]) -> [(title: String, items: [TransferItem])] {
    var order: [String] = []
    var map: [String: [TransferItem]] = [:]
    for item in items {
        if map[item.section] == nil { order.append(item.section) }
        map[item.section, default: []].append(item)
    }
    return order.map { ($0, map[$0] ?? []) }
}

// MARK: - Export

struct ExportView: View {
    let state: TransferState
    private let items: [DataCategory: [TransferItem]]
    @Environment(\.dismiss) private var dismiss
    @State private var picks: [DataCategory: Set<String>]
    @State private var format = TransferFileWriter.Format.json
    @State private var share: SharePayload?
    @State private var shared = false
    @State private var failed = false

    init(focus: DataCategory?, state: TransferState) {
        self.state = state
        let categories = TransferStore.shopCategories + TransferStore.codeCategories + [.nxShortcuts]
        let items = Dictionary(uniqueKeysWithValues: categories.map { ($0, DataExport.items($0, in: state, unit: AppUnit.current)) })
        self.items = items
        _picks = State(initialValue: items.filter { focus == nil || $0.key == focus }.mapValues { Set($0.map(\.id)) })
    }

    private func all(_ category: DataCategory) -> Set<String> { Set((items[category] ?? []).map(\.id)) }
    private var pickedCategories: Int { picks.values.filter { !$0.isEmpty }.count }
    private var everything: Bool { items.keys.allSatisfy { picks[$0, default: []] == all($0) } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(TransferStore.shopCategories) { row($0) }
                } header: {
                    SectionTitle("My shop")
                }
                Section {
                    ForEach(TransferStore.codeCategories) { row($0) }
                } header: {
                    SectionTitle("CNC codes")
                }
                Section {
                    row(.nxShortcuts)
                } header: {
                    SectionTitle("CAD / CAM")
                }
                Section {
                    Picker("Save as", selection: $format) {
                        Text("One file (JSON)").tag(TransferFileWriter.Format.json)
                        Text("Spreadsheets (CSV)").tag(TransferFileWriter.Format.csv)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("export-format")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } header: {
                    SectionTitle("Save as")
                } footer: {
                    Text("One file holds everything you pick, and is best for a backup. CSV opens in Excel, one file per category.")
                }
                Section {
                    NavigationLink("How to edit the files in Excel") { ExcelHelpView().backLink("Export") }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(10)
            .environment(\.defaultMinListRowHeight, 40)
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(shared ? "Done" : "Cancel") { dismiss() }
                        .accessibilityIdentifier("export-close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(everything ? "None" : "All") {
                        picks = everything ? [:] : items.mapValues { Set($0.map(\.id)) }
                    }
                    .accessibilityIdentifier("export-all")
                }
            }
            .safeAreaInset(edge: .bottom) {
                BottomButton(title: pickedCategories == 0 ? "Pick something to export" : "Export \(pickedCategories) \(pickedCategories == 1 ? "category" : "categories")",
                             identifier: "export-run", enabled: pickedCategories > 0, action: export)
            }
            .sheet(item: $share) { payload in
                ActivityView(items: payload.urls) { share = nil }
            }
            .alert("Not exported", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The file could not be written. Check that the iPhone has free space.")
            }
        }
    }

    private func row(_ category: DataCategory) -> some View {
        let total = items[category]?.count ?? 0
        let count = picks[category]?.count ?? 0
        let noun = category.isCodes ? (total == 1 ? " file" : " files") : ""
        return CategoryRow(category: category, tick: count == 0 ? .off : count == total ? .on : .some,
                           count: count == 0 ? "\(total)\(noun)" : count == total ? "All \(total)\(noun)" : "\(count) of \(total)\(noun)") {
            picks[category] = count == total ? [] : all(category)
        } detail: {
            EmptyView()
        } destination: {
            ExportItemsView(category: category, items: items[category] ?? [],
                            picked: Binding(get: { picks[category] ?? [] }, set: { picks[category] = $0 }))
                .backLink("Export")
        }
        .disabled(total == 0)
    }

    private func export() {
        do {
            let snapshot = DataExport.snapshot(state, picks: picks, exportedAt: Timestamp.now(), unit: AppUnit.current)
            share = SharePayload(urls: try TransferFileWriter.write(snapshot, format: format))
            shared = true
        } catch {
            failed = true
        }
    }
}

/// The items of one category, to tick one by one.
private struct ExportItemsView: View {
    private enum Filter: Hashable { case all, selected, favorites, edited }

    let category: DataCategory
    let items: [TransferItem]
    @Binding var picked: Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var filter = Filter.all

    private var filters: [(Filter, String)] {
        var list: [(Filter, String)] = [(.all, "All"), (.selected, "Selected \(picked.count)")]
        if items.contains(where: \.isFavorite) { list.append((.favorites, "Favorites")) }
        if items.contains(where: \.isEdited) { list.append((.edited, "Edited")) }
        return list
    }

    private var shown: [TransferItem] {
        items.filter { item in
            switch filter {
            case .all: return item.matches(query)
            case .selected: return picked.contains(item.id) && item.matches(query)
            case .favorites: return item.isFavorite && item.matches(query)
            case .edited: return item.isEdited && item.matches(query)
            }
        }
    }

    var body: some View {
        let list = shown
        let ids = Set(list.map(\.id))
        List {
            TabsRow(title: "Show", selection: $filter, options: filters, identifier: "export-filter")
            if list.isEmpty {
                ContentUnavailableView("Nothing here", systemImage: "tray")
            }
            ForEach(sections(list), id: \.title) { section in
                let group = Set(section.items.map(\.id))
                let full = group.isSubset(of: picked)
                Section {
                    ForEach(section.items) { item in
                        Button {
                            if picked.contains(item.id) { picked.remove(item.id) } else { picked.insert(item.id) }
                        } label: {
                            HStack(spacing: 10) {
                                TickImage(tick: picked.contains(item.id) ? .on : .off)
                                ItemText(item: item)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(picked.contains(item.id) ? "Picked" : "Not picked")
                        .accessibilityIdentifier("item-\(item.title)")
                    }
                } header: {
                    PickHeader(title: section.title, button: full ? "Select none" : "Select \(group.count)") {
                        if full { picked.subtract(group) } else { picked.formUnion(group) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(10)
        .environment(\.defaultMinListRowHeight, 38)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: category == .tools ? "Search tools, sizes, T numbers" : "Search")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle(TransferStore.title(category))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(ids.isSubset(of: picked) ? "Select none" : "Select all") {
                    if ids.isSubset(of: picked) { picked.subtract(ids) } else { picked.formUnion(ids) }
                }
                .accessibilityIdentifier("items-all")
            }
        }
        .safeAreaInset(edge: .bottom) {
            BottomButton(title: "Done · \(picked.count) selected", identifier: "items-done") { dismiss() }
        }
    }
}

// MARK: - Import

struct ImportView: View {
    @ObservedObject var session: ImportSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var confirmRemoval = false
    @State private var failed = false

    private var everything: Bool {
        session.plans.allSatisfy { session.decisions.included.contains($0.category) && session.decisions.off[$0.category, default: []].isEmpty }
    }

    var body: some View {
        NavigationStack {
            if let results = session.results {
                ImportResultView(results: results) { dismiss() }
            } else {
                form
            }
        }
        .interactiveDismissDisabled()
    }

    private var form: some View {
        List {
            Section {
                ForEach(session.files) { file in
                    FileRow(file: file) { session.setTarget($0, for: file.id) }
                        .swipeActions { Button("Remove", role: .destructive) { session.remove(file.id) } }
                }
            } header: {
                PickHeader(title: session.files.count == 1 ? "1 file" : "\(session.files.count) files", button: "Add files") { adding = true }
            } footer: {
                if session.files.contains(where: { !$0.choices.isEmpty }) {
                    Text("The app asks for the machine only when the file name does not say it.")
                }
            }
            if !session.warnings.isEmpty {
                Section {
                    ForEach(session.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
            if !session.plans.isEmpty {
                Section {
                    ForEach(session.plans) { row($0) }
                } header: {
                    SectionTitle(session.files.count == 1 ? "In this file" : "In these files")
                }
                Section {
                    Picker("If it is already on this iPhone", selection: $session.decisions.choice) {
                        Text("Keep mine").tag(ImportChoice.keepMine)
                        Text("Use the file").tag(ImportChoice.useFile)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("import-choice")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } header: {
                    SectionTitle("If it is already on this iPhone")
                } footer: {
                    Text("Applies to items marked different. Tap › to change it for one item.")
                }
                Section {
                    Toggle(isOn: $session.decisions.removeMissing) {
                        TitleSubtitle(title: "Remove what is not in the file", subtitle: "Only in the categories you picked")
                    }
                    .accessibilityIdentifier("import-remove")
                } header: {
                    SectionTitle("Clean up")
                } footer: {
                    if session.decisions.removeMissing { Text("Built-in materials and CNC code files are never removed.") }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(10)
        .environment(\.defaultMinListRowHeight, 40)
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .accessibilityIdentifier("import-cancel")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(everything ? "None" : "All") {
                    session.decisions.included = everything ? [] : Set(session.plans.map(\.category))
                    session.decisions.off = [:]
                }
                .disabled(session.plans.isEmpty)
                .accessibilityIdentifier("import-all")
            }
        }
        .safeAreaInset(edge: .bottom) {
            BottomButton(title: buttonTitle, identifier: "import-run", enabled: session.changeCount > 0 && !session.needsTarget) {
                if session.removalCount > 0 { confirmRemoval = true } else { run() }
            }
        }
        .pickFiles(isPresented: $adding) { session.add($0) }
        .confirmationDialog("Remove \(session.removalCount) \(session.removalCount == 1 ? "item" : "items") from this iPhone?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Import and remove", role: .destructive) { run() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They are not in the file. You can undo the import afterwards.")
        }
        .alert("Not imported", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The data could not be saved. Your lists are as they were.")
        }
    }

    private var buttonTitle: String {
        if session.needsTarget { return "Pick the machine first" }
        let count = session.changeCount
        return count == 0 ? "Nothing to import" : "Import \(count) \(count == 1 ? "change" : "changes")"
    }

    private func run() {
        do { try session.run(in: context) } catch { failed = true }
    }

    private func row(_ plan: ImportCategoryPlan) -> some View {
        let included = session.decisions.included.contains(plan.category)
        let off = session.decisions.off[plan.category, default: []].count
        let total = plan.items.count
        let isOn = included && off < total - plan.count(.same) || included && plan.count(.same) == total
        return CategoryRow(category: plan.category, tick: !isOn ? .off : off == 0 ? .on : .some, count: "\(isOn ? total - off : 0) of \(total)") {
            if isOn && off == 0 {
                session.decisions.included.remove(plan.category)
            } else {
                session.decisions.included.insert(plan.category)
                session.decisions.off[plan.category] = []
            }
        } detail: {
            counts(plan)
                .font(.caption)
        } destination: {
            ImportItemsView(session: session, plan: plan)
                .backLink("Import")
        }
    }

    private func counts(_ plan: ImportCategoryPlan) -> Text {
        var parts: [Text] = []
        let new = plan.count(.new), different = plan.count(.different), same = plan.count(.same)
        if new > 0 { parts.append(Text("\(new) new").foregroundStyle(.green)) }
        if different > 0 { parts.append(Text("\(different) different").foregroundStyle(.orange)) }
        let removals = session.decisions.removalCount(plan)
        if same > 0 {
            parts.append(Text(same == plan.items.count && removals == 0 ? "\(same) same, nothing to do" : "\(same) same").foregroundStyle(Theme.secondary))
        }
        if removals > 0 { parts.append(Text("removes \(removals)").foregroundStyle(.red)) }
        return parts.dropFirst().reduce(parts.first ?? Text("")) { $0 + Text(" · ").foregroundStyle(Theme.secondary) + $1 }
    }
}

/// A picked file: what the app found in it, or why it cannot be used.
private struct FileRow: View {
    let file: ReadFile
    let pick: (CodeTarget) -> Void

    private func title(_ target: CodeTarget) -> String {
        let machine = TransferStore.title(.codes(target.machine))
        return Set(file.choices.map(\.kind)).count > 1 ? "\(machine) · \(target.kind.listTitle)" : machine
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .font(.subheadline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                switch file.state {
                case .ready: Text(file.detail).font(.caption).foregroundStyle(Theme.secondary)
                case .needsTarget: Text("\(file.detail). Which machine?").font(.caption).foregroundStyle(.orange)
                case .failed(let message): Text(message).font(.caption).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 4)
            if !file.choices.isEmpty {
                Menu {
                    ForEach(file.choices, id: \.self) { target in
                        Button(title(target)) { pick(target) }
                    }
                } label: {
                    Text("\(file.target.map(title) ?? "Choose") ▾").font(.subheadline)
                }
                .accessibilityIdentifier("file-machine-\(file.name)")
            } else if file.state == .ready {
                Text("Ready").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
            } else {
                Text("Not used").font(.subheadline).foregroundStyle(Theme.secondary)
            }
        }
    }
}

/// One category of a file: new, different, and same items.
private struct ImportItemsView: View {
    @ObservedObject var session: ImportSession
    let plan: ImportCategoryPlan
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var category: DataCategory { plan.category }

    private func items(_ status: ImportStatus) -> [ImportItem] { plan.items.filter { $0.status == status && $0.item.matches(query) } }

    private func set(_ items: [ImportItem], on: Bool) {
        let ids = Set(items.map(\.id))
        if !session.decisions.included.contains(category) {
            // The category was off: start from nothing picked.
            guard on else { return }
            session.decisions.included.insert(category)
            session.decisions.off[category] = Set(plan.items.filter { $0.status != .same }.map(\.id))
        }
        if on { session.decisions.off[category, default: []].subtract(ids) } else { session.decisions.off[category, default: []].formUnion(ids) }
    }

    private func isOn(_ item: ImportItem) -> Bool { session.decisions.isOn(category, item) }

    var body: some View {
        let new = items(.new), different = items(.different), same = items(.same)
        let pickable = new + different
        List {
            if !new.isEmpty {
                Section {
                    ForEach(new) { item in
                        button(item) { ItemText(item: item.item) }
                    }
                } header: {
                    header("New", new)
                }
            }
            if !different.isEmpty {
                Section {
                    ForEach(different) { item in
                        HStack(spacing: 8) {
                            button(item) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.item.title).font(.subheadline).foregroundStyle(Theme.label)
                                    Text("Mine: \(item.mine)").font(.caption).foregroundStyle(Theme.secondary)
                                        .multilineTextAlignment(.leading)
                                    Text("File: \(item.file)").font(.caption).foregroundStyle(Theme.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            choiceMenu(item)
                        }
                    }
                } header: {
                    header("Different on this iPhone", different)
                } footer: {
                    Text(category.isCodes ? "▾ = Use the file, or Keep mine" : "▾ = Use the file, Keep mine, or Keep both")
                }
            }
            if !same.isEmpty {
                Section {
                    ForEach(same) { ItemText(item: $0.item) }
                } header: {
                    SectionTitle("Same")
                } footer: {
                    Text("These match what you have, so there is nothing to do.")
                }
            }
            if new.isEmpty && different.isEmpty && same.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(10)
        .environment(\.defaultMinListRowHeight, 38)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search this file")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle(TransferStore.title(category))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                let full = pickable.allSatisfy(isOn)
                Button(full ? "Select none" : "Select all") { set(pickable, on: !full) }
                    .disabled(pickable.isEmpty)
                    .accessibilityIdentifier("items-all")
            }
        }
        .safeAreaInset(edge: .bottom) {
            let count = session.decisions.changeCount(plan)
            BottomButton(title: "Done · \(count) \(count == 1 ? "change" : "changes")", identifier: "items-done") { dismiss() }
        }
    }

    private func header(_ title: String, _ items: [ImportItem]) -> some View {
        let full = items.allSatisfy(isOn)
        return PickHeader(title: title, button: full ? "Select none" : "Select \(items.count)") { set(items, on: !full) }
    }

    private func button<Label: View>(_ item: ImportItem, @ViewBuilder label: () -> Label) -> some View {
        Button {
            set([item], on: !isOn(item))
        } label: {
            HStack(spacing: 10) {
                TickImage(tick: isOn(item) ? .on : .off)
                label()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityValue(isOn(item) ? "Picked" : "Not picked")
        .accessibilityIdentifier("item-\(item.item.title)")
    }

    private func choiceMenu(_ item: ImportItem) -> some View {
        Menu {
            ForEach(ImportChoice.allCases.filter { !category.isCodes || $0 != .keepBoth }) { choice in
                Button(choice.title) { session.decisions.choices[category, default: [:]][item.id] = choice }
            }
        } label: {
            Text("\(session.decisions.choice(category, item).title) ▾")
                .font(.footnote)
                .fixedSize()
        }
        .disabled(!isOn(item))
        .accessibilityIdentifier("choice-\(item.item.title)")
    }
}

private struct ImportResultView: View {
    let results: [ImportCategoryResult]
    let close: () -> Void
    @State private var confirmUndo = false

    var body: some View {
        List {
            Section {
                ForEach(results.filter { $0.changes > 0 }) { result in
                    HStack {
                        TitleSubtitle(title: TransferStore.title(result.category), subtitle: words(result))
                        Spacer()
                        Text("\(result.changes)").foregroundStyle(Theme.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("result-\(result.category.id)")
                }
            } header: {
                SectionTitle("Changed")
            }
            let left = results.filter { $0.same + $0.skipped > 0 || !$0.included }
            if !left.isEmpty {
                Section {
                    ForEach(left) { result in
                        TitleSubtitle(title: TransferStore.title(result.category), subtitle: leftWords(result))
                    }
                } header: {
                    SectionTitle("Left alone")
                }
            }
            Section {
                Button {
                    confirmUndo = true
                } label: {
                    TitleSubtitle(title: "Undo this import", subtitle: "Puts everything back as it was")
                }
                .accessibilityIdentifier("result-undo")
            } header: {
                SectionTitle("Changed your mind?")
            } footer: {
                Text("Undo stays in Settings until the next import.")
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(10)
        .navigationTitle("Import finished")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", action: close)
                    .accessibilityIdentifier("result-done")
            }
        }
        .undoImport(isPresented: $confirmUndo, onDone: close)
    }

    private func words(_ result: ImportCategoryResult) -> String {
        [(result.added, "added"), (result.replaced, "replaced"), (result.removed, "removed")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " · ")
    }

    private func leftWords(_ result: ImportCategoryResult) -> String {
        guard result.included else { return "Not picked" }
        return [(result.same, "same as the file"), (result.skipped, "kept as you had it")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " · ")
    }
}

// MARK: - Restore and help

/// Settings > Restore built-in data: goes back to what came with the app, one list at a time.
struct RestoreDataView: View {
    @ObservedObject private var codes = CodeLibrary.shared
    @ObservedObject private var feeds = FeedsStore.shared
    @State private var codeFile: CodeTarget?
    @State private var confirmShortcuts = false
    @State private var confirmMaterials = false

    private var imported: [CodeTarget] {
        codes.machines.flatMap { machine in
            machine.kinds.filter { codes.importedDate(machine, $0) != nil }.map { CodeTarget(machine: machine.id, kind: $0) }
        }
    }

    private func name(_ target: CodeTarget) -> String { "\(TransferStore.title(.codes(target.machine))) · \(target.kind.listTitle)" }

    var body: some View {
        List {
            Section {
                if imported.isEmpty {
                    Text("Every code file is the one that came with the app.")
                        .foregroundStyle(Theme.secondary)
                }
                ForEach(imported, id: \.self) { target in
                    Button {
                        codeFile = target
                    } label: {
                        TitleSubtitle(title: name(target), subtitle: date(target))
                    }
                    .accessibilityIdentifier("restore-\(target.machine)-\(target.kind.rawValue)")
                }
            } header: {
                SectionTitle("CNC codes")
            } footer: {
                if !imported.isEmpty { Text("Tap a file you imported to go back to the one that came with the app.") }
            }
            Section {
                Button("Restore NX shortcuts") { confirmShortcuts = true }
                    .accessibilityIdentifier("restore-nx")
                Button("Restore every material") { confirmMaterials = true }
                    .disabled(!feeds.book.materials.contains { $0.isModified })
                    .accessibilityIdentifier("restore-materials")
            } header: {
                SectionTitle("Lists")
            } footer: {
                Text("Export first if you want to keep your version.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Restore built-in data")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Go back to the file that came with the app?", isPresented: Binding(get: { codeFile != nil }, set: { if !$0 { codeFile = nil } }),
                            titleVisibility: .visible, presenting: codeFile) { target in
            Button("Use the app's file", role: .destructive) {
                if let machine = codes.machine(id: target.machine) { codes.restoreBuiltIn(machine, target.kind) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { target in
            Text("Your imported \(name(target)) is removed from this iPhone.")
        }
        .confirmationDialog("Restore the default shortcuts?", isPresented: $confirmShortcuts, titleVisibility: .visible) {
            Button("Restore defaults", role: .destructive) { NXShortcutStore.shared.restoreDefaults() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your changes, added shortcuts, and deletions are replaced by the list that came with the app.")
        }
        .confirmationDialog("Restore every material?", isPresented: $confirmMaterials, titleVisibility: .visible) {
            Button("Restore all", role: .destructive) { feeds.book.restoreAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every edited value goes back to its default. Your own materials stay, back as they were made.")
        }
    }

    private func date(_ target: CodeTarget) -> String {
        guard let machine = codes.machine(id: target.machine), let date = codes.importedDate(machine, target.kind) else { return "" }
        return "Imported \(date.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

/// How the CSV files are laid out.
struct ExcelHelpView: View {
    var body: some View {
        List {
            Section {
                Text("Export as Spreadsheets (CSV), open the file in Excel, change it, save it as CSV UTF-8, then import it here.")
                Text("Keep the header row. Columns are found by name, so you can move them. If you delete a column, the app keeps what it has for it. A blank cell clears the value.")
                Text("Sizes are inches and speeds are sfm, even when the app shows mm. Write decimals with a point, like 0.5.")
            } header: {
                SectionTitle("Editing")
            }
            Section {
                Text("A tool has one row for each of its materials, with the tool's own columns repeated.")
                Text("To add a tool, leave Tool ID blank. Keep the IDs that are there: they tell the app which tool to update.")
                Text("Write threads with their type, like 1/4-20 UNC. Excel can turn a plain 1/4-20 into a date.")
            } header: {
                SectionTitle("My Tools")
            }
            Section {
                Text("Code (Variable in Variables.csv) and Name are needed. Any column the app does not know shows as its own section on the code's page.")
                Text("In Letters, write each letter as \"X: what it does\" and split them with \";\". Add [#2] at the end to show the macro variable it fills, or [=1] in Parameters to show the value set.")
            } header: {
                SectionTitle("CNC codes")
            }
        }
        .font(.subheadline)
        .listStyle(.insetGrouped)
        .navigationTitle("Editing in Excel")
        .navigationBarTitleDisplayMode(.inline)
    }
}
