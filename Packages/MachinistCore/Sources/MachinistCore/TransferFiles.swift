import Foundation

// MARK: - CSV tables

public enum TransferError: Error, Equatable, CustomStringConvertible {
    case notText
    case empty
    case unknownColumns
    case row(Int, String)
    case noRows
    /// A file chosen for one category that holds something else. The text is the whole message.
    case wrongFile(String)

    public var description: String {
        switch self {
        case .notText: return "Not a text file. In Excel, save it as CSV UTF-8."
        case .empty: return "The file is empty."
        case .unknownColumns: return "The app does not know these columns. Keep the header row from an exported file."
        case .row(let number, let message): return "Row \(number): \(message)"
        case .noRows: return "The file has a header but no rows."
        case .wrongFile(let message): return message
        }
    }
}

/// A CSV with a header. Columns are found by name, so they can be moved, added, or left out.
struct TransferTable {
    var headers: [String]
    var rows: [[String]]

    init(_ text: String) throws {
        let all = CSVReader.rows(text)
        guard let header = all.first else { throw TransferError.empty }
        headers = header.map(Self.key)
        rows = Array(all.dropFirst())
    }

    static func key(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    func has(_ column: String) -> Bool { headers.contains(Self.key(column)) }

    func row(_ index: Int) -> Row { Row(table: self, index: index) }

    struct Row {
        let table: TransferTable
        let index: Int

        func text(_ column: String) -> String {
            guard let i = table.headers.firstIndex(of: TransferTable.key(column)), i < table.rows[index].count else { return "" }
            return table.rows[index][i].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        /// The sheet's row number, counting the header as 1.
        func fail(_ message: String) -> TransferError { .row(index + 2, message) }

        /// Blank reads as nil. "10,000" and "75%" read as numbers; "0,5" does not, so it is never taken for 5.
        func number(_ column: String) throws -> Double? {
            var value = text(column)
            if value.hasSuffix("%") { value = value.dropLast().trimmingCharacters(in: .whitespaces) }
            guard !value.isEmpty else { return nil }
            if value.contains(",") {
                let parts = value.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)[0].split(separator: ",", omittingEmptySubsequences: false)
                if (1...3).contains(parts[0].count), parts.dropFirst().allSatisfy({ $0.count == 3 }) {
                    value = value.replacingOccurrences(of: ",", with: "")
                }
            }
            guard let parsed = Double(value), parsed.isFinite, parsed >= 0 else {
                throw fail("\(column) \"\(text(column))\" is not a number the app can use. Write it like 0.5.")
            }
            return parsed
        }
    }
}

public enum TransferCSV {
    static func text(_ rows: [[String]]) -> String {
        rows.map { $0.map(BackupCodec.escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    // MARK: Tools

    static let toolColumns = [
        "Tool ID", "Type", "Name", "T number", "Manufacturer", "Tool material", "Diameter in", "Flutes", "Point angle deg", "Coating",
        "Thread", "Major diameter in", "Pitch in", "Thread percent", "Other sizes", "Favorite", "Tool notes",
        "Material", "Operation", "Machine", "Surface speed sfm", "Feed in per tooth or rev", "DOC in", "WOC in", "Peck in",
        "Material thread percent", "Material notes",
    ]

    /// One row per material on a tool, with the tool's own columns repeated. The thread has its type with it
    /// ("1/4-20 UNC"), because Excel can read a bare 1/4-20 as a date.
    static func tools(_ tools: [ToolSnapshot]) -> String {
        var rows = [toolColumns]
        for tool in tools {
            let isTap = tool.kind == .tap
            let own = [
                tool.id.uuidString, tool.type.rawValue, tool.name, tool.toolNumber, tool.maker, tool.toolMaterial.rawValue,
                BackupCodec.entered(tool.diameterInches), tool.fluteCount == 0 ? "" : "\(tool.fluteCount)",
                tool.kind == .drill || tool.pointAngleDegrees != 118 ? BackupCodec.number(tool.pointAngleDegrees) : "",
                tool.coating, tool.threadName, BackupCodec.entered(tool.majorDiameterInches), BackupCodec.entered(tool.pitchInches),
                isTap || tool.threadPercent != TapChart.cutTargetPercent ? BackupCodec.number(tool.threadPercent) : "",
                tool.specs.csv, tool.isFavorite ? "yes" : "", tool.notes,
            ]
            if tool.materials.isEmpty { rows.append(own + Array(repeating: "", count: toolColumns.count - own.count)) }
            for m in tool.materials {
                rows.append(own + [
                    m.name, m.operation, m.machineName, BackupCodec.entered(m.surfaceFeetPerMinute), BackupCodec.entered(m.chipInches),
                    BackupCodec.entered(m.depthOfCutInches), BackupCodec.entered(m.widthOfCutInches), BackupCodec.entered(m.peckInches),
                    m.threadPercent.map(BackupCodec.number) ?? "", m.notes,
                ])
            }
        }
        return text(rows)
    }

    /// Reads MyTools.csv. A column that was left out keeps what the phone has; a blank cell clears the value.
    /// A tool with no ID is matched by type, name, and T number, else it is new.
    static func readTools(_ table: TransferTable, state: TransferState, machines: [MachineProfile], materials: [CutMaterialEntry],
                          now: String, warnings: inout [String]) throws -> [ToolSnapshot] {
        guard !table.rows.isEmpty else { throw TransferError.noRows }
        var order: [String] = []
        var groups: [String: [Int]] = [:]
        for index in table.rows.indices {
            let row = table.row(index)
            let id = row.text("Tool ID")
            let key = UUID(uuidString: id)?.uuidString ?? [id, row.text("Type"), row.text("Name"), row.text("T number")].joined(separator: "\u{1f}").lowercased()
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(index)
        }
        var taken = Set(order.compactMap { UUID(uuidString: $0) })
        var unknownMachines = Set<String>()
        var result: [ToolSnapshot] = []
        for key in order {
            let indices = groups[key] ?? []
            let row = table.row(indices[0])
            let typeText = row.text("Type")
            let type = ToolType.allCases.first { DataImport.sameName($0.rawValue, typeText) || DataImport.sameName($0.title, typeText) }
            var mine: ToolSnapshot?
            if let id = UUID(uuidString: key) {
                mine = state.tools.first { $0.id == id }
            } else {
                mine = state.tools.first {
                    !taken.contains($0.id) && $0.type == type && DataImport.sameName($0.name, row.text("Name"))
                        && $0.toolNumber.caseInsensitiveCompare(row.text("T number")) == .orderedSame
                }
                if let mine { taken.insert(mine.id) }
            }
            guard let type = type ?? (typeText.isEmpty ? mine?.type : nil) else {
                throw row.fail(typeText.isEmpty ? "Type is blank." : "The app has no tool type \"\(typeText)\". Use one such as endMill, drill, or tap.")
            }
            var tool = mine ?? ToolSnapshot(id: UUID(uuidString: key) ?? UUID(), type: type, name: "", createdAt: now)
            tool.type = type
            tool.updatedAt = now
            if table.has("Name") { tool.name = row.text("Name") }
            if tool.name.isEmpty { throw row.fail("Name is blank.") }
            if table.has("T number") { tool.toolNumber = row.text("T number") }
            if table.has("Manufacturer") { tool.maker = row.text("Manufacturer") }
            if table.has("Tool material") {
                let text = row.text("Tool material")
                guard let material = text.isEmpty ? .carbide : CutToolMaterial.allCases.first(where: { DataImport.sameName($0.rawValue, text) }) else {
                    throw row.fail("Tool material \"\(text)\" should be carbide or hss.")
                }
                tool.toolMaterial = material
            }
            if table.has("Diameter in") { tool.diameterInches = try row.number("Diameter in") ?? 0 }
            if table.has("Flutes") {
                let flutes = try row.number("Flutes") ?? 0
                guard flutes == flutes.rounded(), flutes < 1000 else { throw row.fail("Flutes should be a whole number.") }
                tool.fluteCount = Int(flutes)
            }
            if table.has("Point angle deg") { tool.pointAngleDegrees = try row.number("Point angle deg") ?? 118 }
            if table.has("Coating") { tool.coating = row.text("Coating") }
            if table.has("Thread"), row.text("Thread") != tool.threadName {
                let split = ThreadName.split(row.text("Thread"))
                tool.threadSize = split.size
                tool.threadSeries = split.series
            }
            // A standard thread fills its own pitch and major diameter when those cells are blank.
            let chart = tool.threadSize.isEmpty ? nil : TapChart.rows.first { LibraryText.normalize($0.designation) == LibraryText.normalize(tool.threadName) }
            if let chart { tool.threadSeries = chart.series }
            if table.has("Major diameter in") { tool.majorDiameterInches = try row.number("Major diameter in") ?? 0 }
            if table.has("Pitch in") { tool.pitchInches = try row.number("Pitch in") ?? 0 }
            if tool.majorDiameterInches == 0 { tool.majorDiameterInches = chart?.majorInches ?? 0 }
            if tool.pitchInches == 0 { tool.pitchInches = chart?.pitchInches ?? 0 }
            if table.has("Thread percent") { tool.threadPercent = try row.number("Thread percent") ?? TapChart.cutTargetPercent }
            if table.has("Other sizes") { tool.specs = ToolSpecs(csv: row.text("Other sizes")) }
            if table.has("Favorite") { tool.isFavorite = ["yes", "true", "y", "x", "1"].contains(row.text("Favorite").lowercased()) }
            if table.has("Tool notes") { tool.notes = row.text("Tool notes") }

            if table.has("Material") {
                var spare = tool.materials
                tool.materials = []
                for index in indices {
                    let row = table.row(index)
                    let name = row.text("Material")
                    guard !name.isEmpty else { continue }
                    let operationText = row.text("Operation")
                    let operation = ToolOperation.allCases.first { DataImport.sameName($0.rawValue, operationText) || DataImport.sameName($0.title, operationText) }
                    if operation == nil, !operationText.isEmpty { throw row.fail("The app has no operation \"\(operationText)\".") }
                    let machineText = row.text("Machine")
                    var machineID = ""
                    if !machineText.isEmpty {
                        if let found = (state.machines + machines).first(where: { DataImport.sameName($0.name, machineText) }) { machineID = found.id }
                        else { unknownMachines.insert(machineText) }
                    }
                    // The phone's row for the same use keeps what the file has no column for.
                    let old = spare.firstIndex {
                        DataImport.sameName($0.name, name) && (!table.has("Operation") || $0.operation == operation?.rawValue ?? "") && (!table.has("Machine") || $0.machineID == machineID)
                    }
                    var material = old.map { spare.remove(at: $0) } ?? MaterialSnapshot(id: UUID(), name: name)
                    if old == nil, let source = (state.materialList + materials).first(where: { DataImport.sameName($0.values.name, name) }) {
                        material.group = source.values.group
                        material.sourceID = source.id
                    }
                    material.name = name
                    material.sortIndex = tool.materials.count
                    if table.has("Operation") { material.operation = operation?.rawValue ?? "" }
                    if table.has("Machine") { material.machineID = machineID }
                    if table.has("Surface speed sfm") { material.surfaceFeetPerMinute = try row.number("Surface speed sfm") ?? 0 }
                    if table.has("Feed in per tooth or rev") { material.chipInches = try row.number("Feed in per tooth or rev") ?? 0 }
                    if table.has("DOC in") { material.depthOfCutInches = try row.number("DOC in") ?? 0 }
                    if table.has("WOC in") { material.widthOfCutInches = try row.number("WOC in") ?? 0 }
                    if table.has("Peck in") { material.peckInches = try row.number("Peck in") ?? 0 }
                    if table.has("Material thread percent") { material.threadPercent = try row.number("Material thread percent") }
                    if table.has("Material notes") { material.notes = row.text("Material notes") }
                    tool.materials.append(material)
                }
            }
            result.append(tool)
        }
        for name in unknownMachines.sorted() {
            warnings.append("\(name) is not on your Machines list, so those speeds come in for any machine. Add or import the machine first to keep the link.")
        }
        return result
    }

    // MARK: Materials

    static let materialNumbers: [(column: String, field: CutMaterialValues.Field)] = [
        ("Mill carbide sfm", .millCarbideSFM), ("Mill HSS sfm", .millHSSSFM), ("Mill feed per tooth at 1/2 in", .millChipAtHalfInch),
        ("Drill carbide sfm", .drillCarbideSFM), ("Drill HSS sfm", .drillHSSSFM), ("Drill feed per rev at 1/2 in", .drillFeedAtHalfInch),
        ("Tap sfm", .tapSFM), ("Turn carbide sfm", .turnCarbideSFM), ("Turn HSS sfm", .turnHSSSFM), ("Turn feed per rev", .turnFeed),
        ("Power hp per in3/min", .unitPower),
    ]

    static func materials(_ list: [CutMaterialEntry]) -> String {
        text([["Material ID", "Name", "Group", "Hardness"] + materialNumbers.map(\.column) + ["Notes"]] + list.map { entry in
            [entry.id, entry.values.name, entry.values.group, entry.values.hardness]
                + materialNumbers.map { BackupCodec.entered(entry.values[$0.field]) } + [entry.values.notes]
        })
    }

    static func readMaterials(_ table: TransferTable, state: TransferState) throws -> [CutMaterialEntry] {
        guard !table.rows.isEmpty else { throw TransferError.noRows }
        let local = state.materialList
        return try table.rows.indices.map { index in
            let row = table.row(index)
            let id = row.text("Material ID"), name = row.text("Name")
            let mine = id.isEmpty ? local.first { DataImport.sameName($0.values.name, name) } : local.first { $0.id == id }
            var entry = mine ?? CutMaterialEntry(id: id.isEmpty ? "custom-" + UUID().uuidString : id, values: .blank)
            if table.has("Name") { entry.values.name = name }
            if entry.values.name.isEmpty { throw row.fail("Name is blank.") }
            if table.has("Group") { entry.values.group = row.text("Group").isEmpty ? "Custom" : row.text("Group") }
            if table.has("Hardness") { entry.values.hardness = row.text("Hardness") }
            for (column, field) in materialNumbers where table.has(column) { entry.values[field] = try row.number(column) ?? 0 }
            if table.has("Notes") { entry.values.notes = row.text("Notes") }
            return entry
        }
    }

    // MARK: Machines

    static let machineNumbers: [(column: String, path: WritableKeyPath<MachineProfile, Double> & Sendable)] = [
        ("Min RPM", \.minRPM), ("Max RPM", \.limits.maxRPM), ("Max feed IPM", \.maxIPM), ("Power HP", \.limits.maxHorsepower),
        ("Peak torque ft-lb", \.peakTorque), ("Peak torque RPM", \.peakTorqueRPM),
        ("Travel X in", \.travelX), ("Travel Y in", \.travelY), ("Travel Z in", \.travelZ),
    ]

    static func machines(_ list: [MachineProfile]) -> String {
        text([["ID", "Name", "Type", "Spindle taper"] + machineNumbers.map(\.column) + ["Notes"]] + list.map { machine in
            [machine.id, machine.name, machine.type.title, machine.spindleTaper]
                + machineNumbers.map { BackupCodec.entered(machine[keyPath: $0.path]) } + [machine.notes]
        })
    }

    static func readMachines(_ table: TransferTable, state: TransferState) throws -> [MachineProfile] {
        guard !table.rows.isEmpty else { throw TransferError.noRows }
        return try table.rows.indices.map { index in
            let row = table.row(index)
            let id = row.text("ID"), name = row.text("Name")
            let mine = state.machines.first { $0.id == id } ?? state.machines.first { DataImport.sameName($0.name, name) }
            var machine = mine ?? MachineProfile(id: id.isEmpty ? UUID().uuidString : id, name: name)
            if table.has("Name") { machine.name = name }
            if machine.name.isEmpty { throw row.fail("Name is blank.") }
            if table.has("Type") {
                let text = row.text("Type")
                guard let type = text.isEmpty ? .other : MachineType(text: text) else {
                    throw row.fail("The app has no machine type \"\(text)\". Use VMC, HMC, Knee mill, Router, Lathe, Drill press, or Other.")
                }
                machine.type = type
            }
            if table.has("Spindle taper") { machine.spindleTaper = row.text("Spindle taper") }
            for (column, path) in machineNumbers where table.has(column) { machine[keyPath: path] = try row.number(column) ?? 0 }
            if table.has("Notes") { machine.notes = row.text("Notes") }
            return machine
        }
    }
}

// MARK: - Reading picked files

/// Which machine and file a CNC code CSV is for.
public struct CodeTarget: Hashable, Sendable {
    public var machine: String
    public var kind: CodeKind

    public init(machine: String, kind: CodeKind) {
        self.machine = machine
        self.kind = kind
    }
}

public struct PickedFile: Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var data: Data
    /// Set by the user for a code CSV whose name does not say where it goes.
    public var target: CodeTarget?
    /// The category it was chosen for; only that part of the file is used. Nil takes everything in the file.
    public var category: DataCategory?

    public init(id: UUID = UUID(), name: String, data: Data, target: CodeTarget? = nil, category: DataCategory? = nil) {
        self.id = id
        self.name = name
        self.data = data
        self.target = target
        self.category = category
    }
}

public struct ReadFile: Identifiable, Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case ready
        /// A code CSV: which machine (and which file, when the name does not say) is not known yet, or was picked by hand.
        case needsTarget([CodeTarget])
        case failed(String)
    }

    public var id: UUID
    public var name: String
    /// "My Tools", "G codes", or "Exported 2026-12-31 · 4 categories".
    public var detail: String
    public var state: State
    public var target: CodeTarget?
    /// The targets to offer when the user may change a picked one.
    public var choices: [CodeTarget] = []
    /// The one category a CSV holds. Nil for a backup, and for a code CSV whose machine is not known yet.
    public var category: DataCategory?
}

public struct ReadResult: Sendable {
    public var files: [ReadFile] = []
    public var incoming = LibrarySnapshot()
    public var warnings: [String] = []
}

public enum TransferReader {
    public static let maxBytes = 30_000_000

    private enum Content { case json(LibrarySnapshot), oldCSV(LibrarySnapshot), tools, materials, machines, manufacturers, shortcuts, codes(CodeKind?) }

    static func kind(of table: TransferTable, name: String) -> CodeKind? {
        // "MakinoF5_GCodes 2.csv" and "GCodes (1).csv" are copies the phone or the browser renamed.
        let base = (name as NSString).deletingPathExtension.lowercased()
        let found = CodeKind.allCases.first { base.contains($0.fileName.lowercased()) }
        return found ?? (table.has("Variable") ? .variable : nil)
    }

    private static func title(_ category: DataCategory, _ machines: [CodeMachine]) -> String {
        switch category {
        case .tools: return "My Tools"
        case .materials: return "Materials"
        case .machines: return "Machines"
        case .manufacturers: return "Manufacturers"
        case .codes(let id): return "\(machines.first { $0.id == id }?.name ?? id) codes"
        case .nxShortcuts: return "NX Shortcuts"
        }
    }

    private static func wrong(_ file: PickedFile, holds: String, _ machines: [CodeMachine]) -> TransferError {
        let article = holds.hasPrefix("NX") || holds.hasPrefix("M codes") ? "an" : "a"
        return .wrongFile("\(file.name) is \(article) \(holds) file, not \(file.category.map { title($0, machines) } ?? "a backup").")
    }

    /// The part of a backup that is for the categories `keep` allows.
    private static func part(_ snapshot: LibrarySnapshot, _ keep: (DataCategory) -> Bool) -> LibrarySnapshot {
        var result = snapshot
        if !keep(.tools) { result.tools = []; result.customMaterials = [] }
        if !keep(.materials) { result.materialList = nil }
        if !keep(.machines) { result.machines = nil }
        if !keep(.manufacturers) { result.manufacturers = nil }
        result.codes = snapshot.codes?.filter { keep(.codes($0.machine)) }
        if !keep(.nxShortcuts) { result.nxShortcuts = nil }
        return result
    }

    private static func content(of file: PickedFile) throws -> (Content, TransferTable?) {
        guard !file.data.isEmpty else { throw TransferError.empty }
        guard file.data.count <= maxBytes else { throw TransferError.notText }
        guard let text = String(data: file.data, encoding: .utf8) ?? String(data: file.data, encoding: .isoLatin1), !text.contains("\0") else { throw TransferError.notText }
        let start = text.drop { $0.isWhitespace || $0 == "\u{feff}" }
        if start.first == "{" { return (.json(try BackupCodec.decodeJSON(Data(start.utf8))), nil) }
        if start.hasPrefix("# MasterMachinist") || start.hasPrefix("record_type") { return (.oldCSV(try BackupCodec.decodeCSV(text)), nil) }
        let table = try TransferTable(text)
        if table.has("Keys"), table.has("Command") { return (.shortcuts, table) }
        if table.has("Code") || table.has("Variable") || table.has("Item"), table.has("Name") { return (.codes(kind(of: table, name: file.name)), table) }
        if table.has("Mill carbide sfm") || table.has("Material ID") { return (.materials, table) }
        if table.has("Max RPM") || table.has("Max feed IPM") { return (.machines, table) }
        // Chosen for Machines, a sheet with only the basic columns is a machine list, not tools.
        if file.category == .machines, table.has("Name"), !["Tool ID", "Flutes", "Diameter in", "Material"].contains(where: table.has) { return (.machines, table) }
        if table.has("Tool ID") || (table.has("Type") && table.has("Name")) { return (.tools, table) }
        if table.headers.filter({ !$0.isEmpty }) == ["name"] || table.headers.first == "manufacturer" { return (.manufacturers, table) }
        throw TransferError.unknownColumns
    }

    /// Reads every picked file into one document. Each file works out its own category from its columns.
    /// A file that cannot be read says why and the others still load. When two files hold the same item, the later file wins.
    /// A file chosen for one category takes the place of a backup's part for that category.
    public static func read(_ files: [PickedFile], state: TransferState, machines codeMachines: [CodeMachine], now: String) -> ReadResult {
        var result = ReadResult()
        var tools: [ToolSnapshot] = [], custom: [CustomMaterialSnapshot] = [], materials: [CutMaterialEntry] = []
        var machines: [MachineProfile] = [], makers: [String] = [], codes: [CodeFileSnapshot] = [], shortcuts: [NXShortcut] = []
        func put<T, K: Equatable>(_ items: [T], into list: inout [T], by key: (T) -> K) {
            for item in items {
                if let i = list.firstIndex(where: { key($0) == key(item) }) { list[i] = item } else { list.append(item) }
            }
        }
        func describe(_ error: Error) -> String {
            switch error {
            case let e as TransferError: return e.description
            case let e as BackupError: return e.description
            case let e as NXShortcutError: return e.description
            case let e as CodeReferenceError: return e.description
            default: return "The file could not be read."
            }
        }
        var out = [ReadFile?](repeating: nil, count: files.count)
        var toolTables: [(Int, TransferTable)] = []
        let claimed = Set(files.compactMap(\.category))
        for (index, file) in files.enumerated() {
            var info = ReadFile(id: file.id, name: file.name, detail: "", state: .ready)
            do {
                let (content, table) = try content(of: file)
                func expect(_ category: DataCategory) throws {
                    guard file.category == nil || file.category == category else { throw wrong(file, holds: title(category, codeMachines), codeMachines) }
                    info.category = category
                }
                switch content {
                case .json(let whole), .oldCSV(let whole):
                    let snapshot = part(whole) { file.category == nil ? !claimed.contains($0) : $0 == file.category }
                    let known = (snapshot.codes ?? []).filter { code in codeMachines.contains { $0.id == code.machine && $0.kinds.contains(code.kind) } }
                    for code in snapshot.codes ?? [] where !known.contains(code) {
                        result.warnings.append("This app has no \(code.kind.listTitle) for a machine called \(code.machine), so that part is left out.")
                    }
                    for code in known { _ = try CodeReference.entries(kind: code.kind, csv: code.csv) }
                    if let category = file.category, snapshot.tools.isEmpty, (snapshot.materialList ?? []).isEmpty, (snapshot.machines ?? []).isEmpty,
                       (snapshot.manufacturers ?? []).isEmpty, known.isEmpty, (snapshot.nxShortcuts ?? []).isEmpty {
                        throw TransferError.wrongFile("\(file.name) has no \(title(category, codeMachines)) in it.")
                    }
                    put(snapshot.tools, into: &tools) { $0.id }
                    put(snapshot.customMaterials, into: &custom) { $0.id }
                    put(snapshot.materialList ?? [], into: &materials) { $0.id }
                    put(snapshot.machines ?? [], into: &machines) { $0.id }
                    makers += snapshot.manufacturers ?? []
                    put(known, into: &codes) { $0.key }
                    put(snapshot.nxShortcuts ?? [], into: &shortcuts) { $0.id }
                    let machineIDs = Set((whole.codes ?? []).map(\.machine)).filter { id in codeMachines.contains { $0.id == id } }
                    let count = [!whole.tools.isEmpty, whole.materialList?.isEmpty == false, whole.machines?.isEmpty == false,
                                 whole.manufacturers?.isEmpty == false, whole.nxShortcuts?.isEmpty == false].filter { $0 }.count + machineIDs.count
                    info.detail = [whole.exportedAt.map { "Exported \($0.prefix(10))" }, count == 1 ? "1 category" : "\(count) categories"]
                        .compactMap { $0 }.joined(separator: " · ")
                case .tools:
                    try expect(.tools)
                    info.detail = "My Tools"
                    if let table { toolTables.append((index, table)) }
                case .materials:
                    try expect(.materials)
                    info.detail = "Materials"
                    if let table { put(try TransferCSV.readMaterials(table, state: state), into: &materials) { $0.id } }
                case .machines:
                    try expect(.machines)
                    info.detail = "Machines"
                    if let table { put(try TransferCSV.readMachines(table, state: state), into: &machines) { $0.id } }
                case .manufacturers:
                    try expect(.manufacturers)
                    info.detail = "Manufacturers"
                    makers += (table?.rows ?? []).compactMap(\.first)
                case .shortcuts:
                    try expect(.nxShortcuts)
                    info.detail = "NX Shortcuts"
                    shortcuts += try NXShortcutList.parse(String(data: file.data, encoding: .utf8) ?? String(data: file.data, encoding: .isoLatin1) ?? "")
                case .codes(let kind):
                    info.detail = kind?.listTitle ?? "CNC codes"
                    let named = codeMachines.first { file.name.lowercased().hasPrefix($0.id.lowercased() + "_") }
                    var choices = codeMachines.flatMap { machine in machine.kinds.map { CodeTarget(machine: machine.id, kind: $0) } }
                    if let kind { choices = choices.filter { $0.kind == kind } }
                    if let category = file.category {
                        guard case .codes(let id) = category else { throw wrong(file, holds: info.detail, codeMachines) }
                        if let named, named.id != id { throw wrong(file, holds: title(.codes(named.id), codeMachines), codeMachines) }
                        choices = choices.filter { $0.machine == id }
                        if choices.isEmpty { throw TransferError.wrongFile("\(file.name) has \(info.detail), and \(codeMachines.first { $0.id == id }?.name ?? id) has no list for them.") }
                    }
                    var target = file.target
                    if target == nil, let named, let kind, named.kinds.contains(kind) { target = CodeTarget(machine: named.id, kind: kind) }
                    if target == nil, choices.count == 1 { target = choices[0] }
                    if target == nil || file.target != nil { info.choices = choices }
                    info.target = target
                    guard let target else {
                        info.state = .needsTarget(choices)
                        break
                    }
                    info.detail = target.kind.listTitle
                    info.category = .codes(target.machine)
                    let csv = String(data: file.data, encoding: .utf8) ?? String(data: file.data, encoding: .isoLatin1) ?? ""
                    guard !(try CodeReference.entries(kind: target.kind, csv: csv)).isEmpty,
                          let code = CodeFileSnapshot(machine: target.machine, kind: target.kind, csv: csv) else { throw TransferError.noRows }
                    put([code], into: &codes) { $0.key }
                }
            } catch {
                info.state = .failed(describe(error))
            }
            out[index] = info
        }
        // Tools last: their Machine and Material columns can name things that come in with the other files.
        for (index, table) in toolTables {
            do {
                put(try TransferCSV.readTools(table, state: state, machines: machines, materials: materials, now: now, warnings: &result.warnings), into: &tools) { $0.id }
            } catch {
                out[index]?.state = .failed(describe(error))
            }
        }
        result.files = out.compactMap { $0 }
        result.incoming = LibrarySnapshot(customMaterials: custom, tools: tools, machines: machines, manufacturers: makers,
                                          materialList: materials, codes: codes, nxShortcuts: shortcuts)
        return result
    }
}
