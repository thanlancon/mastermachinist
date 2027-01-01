import Foundation
import SwiftData
import MachinistCore

/// What Undo puts back: the lists the last import changed, as they were before it.
struct ImportUndo: Codable {
    struct CodeFile: Codable {
        var machine: String
        var kind: CodeKind
        /// The imported copy that was in use, or nil when it was the app's own file.
        var text: String?
    }

    var date: Date
    var changes: Int
    var categories: [DataCategory]
    /// Without the code files, which are in `codeFiles`.
    var state: TransferState
    var codeFiles: [CodeFile]
    /// Names the import's tools added to the Manufacturers list.
    var addedManufacturers: [String]
}

/// Gathers the phone's data for an export, carries out an import, and undoes the last one.
@MainActor
final class TransferStore: ObservableObject {
    static let shared = TransferStore()

    /// The last import, while it can still be undone.
    @Published private(set) var undo: ImportUndo?

    private let url: URL

    init(url: URL? = nil) {
        self.url = url ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LastImport.json")
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetStore") {
            try? FileManager.default.removeItem(at: self.url)
        }
        if let data = try? Data(contentsOf: self.url) {
            undo = try? JSONDecoder().decode(ImportUndo.self, from: data)
        }
    }

    // MARK: Reading

    func state(in context: ModelContext) -> TransferState {
        let tools = (try? context.fetch(FetchDescriptor<SDTool>())) ?? []
        let customs = (try? context.fetch(FetchDescriptor<SDCustomMaterial>())) ?? []
        let library = CodeLibrary.shared
        let codes = library.machines.flatMap { machine in
            machine.kinds.compactMap { kind -> CodeFileSnapshot? in
                guard let url = library.currentURL(machine, kind), let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
                return CodeFileSnapshot(machine: machine.id, kind: kind, csv: text)
            }
        }
        return TransferState(
            tools: tools.map { $0.snapshot() },
            customMaterials: customs.map { CustomMaterialSnapshot(id: $0.id, group: $0.groupName, name: $0.name) },
            book: FeedsStore.shared.book,
            machines: FeedsStore.shared.bench.machines,
            manufacturers: FeedsStore.shared.manufacturers,
            codes: codes,
            nxShortcuts: NXShortcutStore.shared.shortcuts
        )
    }

    /// The categories in the order the screens list them.
    static var shopCategories: [DataCategory] { [.tools, .materials, .machines, .manufacturers] }
    static var codeCategories: [DataCategory] { CodeLibrary.shared.machines.map { .codes($0.id) } }

    static func title(_ category: DataCategory) -> String {
        switch category {
        case .tools: return "My Tools"
        case .materials: return "Materials"
        case .machines: return "Machines"
        case .manufacturers: return "Manufacturers"
        case .codes(let id): return CodeLibrary.shared.machine(id: id)?.name ?? id
        case .nxShortcuts: return "NX Shortcuts"
        }
    }

    // MARK: Importing

    func apply(_ incoming: LibrarySnapshot, state: TransferState, plans: [ImportCategoryPlan], decisions: ImportDecisions,
               in context: ModelContext) throws -> [ImportCategoryResult] {
        let outcome = DataImport.apply(incoming, to: state, plans: plans, decisions: decisions)
        let changed = outcome.results.filter { $0.changes > 0 }
        guard !changed.isEmpty else { return outcome.results }
        let categories = changed.map(\.category)

        let library = CodeLibrary.shared
        let codes = outcome.state.codes.filter { !state.codes.contains($0) }
        let oldCodes = codes.map { code in
            ImportUndo.CodeFile(machine: code.machine, kind: code.kind, text: library.importedText(machineID: code.machine, kind: code.kind))
        }
        // The saved tools go first: if they cannot be saved, nothing else changes.
        if categories.contains(.tools) {
            try replaceTools(with: outcome.state.tools, customs: outcome.state.customMaterials, in: context)
        }
        do {
            try library.setImported(codes.map { ImportUndo.CodeFile(machine: $0.machine, kind: $0.kind, text: $0.csv) })
        } catch {
            try? library.setImported(oldCodes)
            if categories.contains(.tools) { try? replaceTools(with: state.tools, customs: state.customMaterials, in: context) }
            throw error
        }
        put(outcome.state, categories: categories)
        let before = FeedsStore.shared.manufacturers
        if categories.contains(.tools) { FeedsStore.shared.absorbManufacturers(outcome.state.tools.map(\.maker)) }

        var saved = state
        saved.codes = []
        let record = ImportUndo(date: Date(), changes: changed.reduce(0) { $0 + $1.changes }, categories: categories, state: saved,
                                codeFiles: oldCodes, addedManufacturers: FeedsStore.shared.manufacturers.filter { !before.contains($0) })
        undo = record
        if let data = try? JSONEncoder().encode(record) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
        return outcome.results
    }

    /// Puts the lists the last import changed back as they were.
    func undoLastImport(in context: ModelContext) throws {
        guard let undo else { return }
        if undo.categories.contains(.tools) {
            try replaceTools(with: undo.state.tools, customs: undo.state.customMaterials, in: context)
        }
        try CodeLibrary.shared.setImported(undo.codeFiles)
        put(undo.state, categories: undo.categories)
        if !undo.categories.contains(.manufacturers), !undo.addedManufacturers.isEmpty {
            FeedsStore.shared.manufacturers.removeAll { undo.addedManufacturers.contains($0) }
        }
        self.undo = nil
        try? FileManager.default.removeItem(at: url)
    }

    /// The lists kept outside the tool library.
    private func put(_ state: TransferState, categories: [DataCategory]) {
        let feeds = FeedsStore.shared
        if categories.contains(.materials) { feeds.book = state.book }
        if categories.contains(.machines) {
            // Speed & Feed and saved setups let go of a machine that is gone.
            for machine in feeds.bench.machines where !state.machines.contains(where: { $0.id == machine.id }) { feeds.deleteMachine(id: machine.id) }
            feeds.bench.machines = state.machines
        }
        if categories.contains(.manufacturers) { feeds.manufacturers = ManufacturerList.normalized(state.manufacturers) }
        if categories.contains(.nxShortcuts) { NXShortcutStore.shared.shortcuts = state.nxShortcuts }
    }

    /// Makes the saved tools match `target`. Tools that are already the same are not touched.
    private func replaceTools(with target: [ToolSnapshot], customs: [CustomMaterialSnapshot], in context: ModelContext) throws {
        let current = try context.fetch(FetchDescriptor<SDTool>())
        let wanted = Dictionary(target.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var kept = Set<UUID>()
        for tool in current {
            if let snapshot = wanted[tool.id], !kept.contains(tool.id), snapshot == tool.snapshot() {
                kept.insert(tool.id)
            } else {
                context.delete(tool)
            }
        }
        for tool in target where !kept.contains(tool.id) {
            LibraryController.insert(tool, in: context)
            kept.insert(tool.id)
        }
        let rows = try context.fetch(FetchDescriptor<SDCustomMaterial>())
        for row in rows where !customs.contains(where: { $0.id == row.id }) { context.delete(row) }
        for item in customs where !rows.contains(where: { $0.id == item.id }) {
            context.insert(SDCustomMaterial(id: item.id, groupName: item.group, name: item.name))
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

// MARK: - Files

/// Writes the picked items to files to share.
enum TransferFileWriter {
    enum Format: String, CaseIterable { case json, csv }

    static func write(_ snapshot: LibrarySnapshot, format: Format, date: Date = Date()) throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        switch format {
        case .json:
            let day = DateFormatter()
            day.locale = Locale(identifier: "en_US_POSIX")
            day.dateFormat = "yyyy-MM-dd"
            let url = folder.appendingPathComponent("MasterMachinist-\(day.string(from: date)).json")
            try BackupCodec.encodeJSON(snapshot).write(to: url, options: .atomic)
            return [url]
        case .csv:
            return try DataExport.csvFiles(snapshot).map { file in
                let url = folder.appendingPathComponent(file.name)
                try Data(file.text.utf8).write(to: url, options: .atomic)
                return url
            }
        }
    }
}

/// One import, from the picked files to the result.
@MainActor
final class ImportSession: ObservableObject, Identifiable {
    let id = UUID()
    /// The list it was opened from, whose category starts as the only one picked. Nil from Settings.
    let focus: DataCategory?
    let state: TransferState

    @Published private(set) var picked: [PickedFile] = []
    @Published private(set) var files: [ReadFile] = []
    @Published private(set) var warnings: [String] = []
    @Published private(set) var plans: [ImportCategoryPlan] = []
    @Published var decisions = ImportDecisions()
    @Published var results: [ImportCategoryResult]?

    private var incoming = LibrarySnapshot()

    init(files: [PickedFile], focus: DataCategory?, state: TransferState) {
        self.focus = focus
        self.state = state
        add(files)
    }

    func add(_ files: [PickedFile]) {
        picked += files
        read()
    }

    func remove(_ id: UUID) {
        picked.removeAll { $0.id == id }
        read()
    }

    func setTarget(_ target: CodeTarget, for id: UUID) {
        guard let index = picked.firstIndex(where: { $0.id == id }) else { return }
        picked[index].target = target
        read()
    }

    private func read() {
        let result = TransferReader.read(picked, state: state, machines: CodeLibrary.shared.machines, now: Timestamp.now())
        files = result.files
        warnings = result.warnings
        incoming = result.incoming
        plans = DataImport.plan(incoming, state: state, unit: AppUnit.current)
        var start = DataImport.startingDecisions(plans)
        if let focus, plans.contains(where: { $0.category == focus }) { start.included.formIntersection([focus]) }
        start.choice = decisions.choice
        start.removeMissing = decisions.removeMissing
        decisions = start
    }

    var changeCount: Int { plans.reduce(0) { $0 + decisions.changeCount($1) } }
    var removalCount: Int { plans.reduce(0) { $0 + decisions.removalCount($1) } }
    var needsTarget: Bool { files.contains { if case .needsTarget = $0.state { return true } else { return false } } }

    func run(in context: ModelContext) throws {
        results = try TransferStore.shared.apply(incoming, state: state, plans: plans, decisions: decisions, in: context)
    }

    /// Copies the picked files into memory. A file that cannot be opened still shows, as empty.
    static func load(_ urls: [URL]) -> [PickedFile] {
        urls.map { url in
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            return PickedFile(name: url.lastPathComponent, data: (try? Data(contentsOf: url)) ?? Data())
        }
    }
}
