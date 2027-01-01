import Foundation

// MARK: - What moves

/// One kind of data that can be exported or imported on its own.
public enum DataCategory: Hashable, Codable, Sendable, Identifiable {
    case tools, materials, machines, manufacturers
    /// One G-Code machine's code files, by machine id.
    case codes(String)
    case nxShortcuts

    public var id: String {
        switch self {
        case .tools: return "tools"
        case .materials: return "materials"
        case .machines: return "machines"
        case .manufacturers: return "manufacturers"
        case .codes(let machine): return "codes-\(machine)"
        case .nxShortcuts: return "nxShortcuts"
        }
    }

    public var isCodes: Bool { if case .codes = self { return true } else { return false } }
}

/// One Materials list entry in a file: its id, then its values side by side.
public struct CutMaterialEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var values: CutMaterialValues

    public init(id: String, values: CutMaterialValues) {
        self.id = id
        self.values = values
    }

    private enum IDKey: String, CodingKey { case id }
    private enum TextKeys: String, CodingKey { case name, group, hardness, notes }

    public init(from decoder: Decoder) throws {
        id = try decoder.container(keyedBy: IDKey.self).decode(String.self, forKey: .id)
        let text = try decoder.container(keyedBy: TextKeys.self)
        let numbers = try decoder.container(keyedBy: CutMaterialValues.Field.self)
        values = .blank
        values.name = try text.decodeIfPresent(String.self, forKey: .name) ?? ""
        values.group = try text.decodeIfPresent(String.self, forKey: .group) ?? "Custom"
        values.hardness = try text.decodeIfPresent(String.self, forKey: .hardness) ?? ""
        values.notes = try text.decodeIfPresent(String.self, forKey: .notes) ?? ""
        for field in CutMaterialValues.Field.allCases {
            values[field] = try numbers.decodeIfPresent(Double.self, forKey: field) ?? 0
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: IDKey.self)
        try c.encode(id, forKey: .id)
        try values.encode(to: encoder)
    }
}

extension CutMaterialValues.Field: CodingKey {}

extension CutMaterialValues {
    static let blank = CutMaterialValues(name: "", group: "Custom", millCarbideSFM: 0, millHSSSFM: 0, millChipAtHalfInch: 0,
                                         drillCarbideSFM: 0, drillHSSSFM: 0, drillFeedAtHalfInch: 0, tapSFM: 0,
                                         turnCarbideSFM: 0, turnHSSSFM: 0, turnFeed: 0, unitPower: 0)
}

/// One machine's CNC code file (G codes, M codes, ...), kept as its table so any extra columns come along.
public struct CodeFileSnapshot: Codable, Equatable, Sendable {
    /// CodeMachine.id, such as "MakinoF5".
    public var machine: String
    public var kind: CodeKind
    public var columns: [String]
    /// One list per row, in column order.
    public var rows: [[String]]

    public init(machine: String, kind: CodeKind, columns: [String], rows: [[String]]) {
        self.machine = machine
        self.kind = kind
        self.columns = columns
        self.rows = rows
    }

    public init?(machine: String, kind: CodeKind, csv: String) {
        let table = CSVReader.rows(csv)
        guard let header = table.first else { return nil }
        let columns = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        self.init(machine: machine, kind: kind, columns: columns, rows: table.dropFirst().map { row in
            columns.indices.map { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespacesAndNewlines) : "" }
        })
    }

    public var key: String { machine + "/" + kind.fileName }

    public var csv: String { TransferCSV.text([columns] + rows) }

    private enum CodingKeys: String, CodingKey { case machine, file, columns, rows }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        machine = try c.decode(String.self, forKey: .machine)
        let file = try c.decode(String.self, forKey: .file)
        guard let kind = CodeKind(fileName: file) else {
            throw DecodingError.dataCorruptedError(forKey: .file, in: c, debugDescription: "Unknown code file \(file)")
        }
        self.kind = kind
        let cells = try c.decode([[String: String]].self, forKey: .rows)
        let found = Set(cells.flatMap(\.keys))
        var columns = try c.decodeIfPresent([String].self, forKey: .columns) ?? []
        // A file made by hand may have no column list: the usual ones come first, in their usual order.
        let usual = ["Code", "Variable", "Name", "Group", "Modal", "Modal Group", "Unit", "Summary", "Syntax", "Letters", "Example", "Notes", "Access", "Related", "Keywords", "Availability"]
        columns += usual.filter { found.contains($0) && !columns.contains($0) }
        columns += found.subtracting(columns).sorted()
        self.columns = columns
        rows = cells.map { row in columns.map { row[$0] ?? "" } }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(machine, forKey: .machine)
        try c.encode(kind.fileName, forKey: .file)
        try c.encode(columns, forKey: .columns)
        try c.encode(rows.map { row in
            Dictionary(zip(columns, row).filter { !$0.1.isEmpty }, uniquingKeysWith: { first, _ in first })
        }, forKey: .rows)
    }
}

/// Everything on the phone that can be exported or imported.
public struct TransferState: Codable, Equatable, Sendable {
    public var tools: [ToolSnapshot]
    public var customMaterials: [CustomMaterialSnapshot]
    public var book: CutMaterialBook
    public var machines: [MachineProfile]
    public var manufacturers: [String]
    public var codes: [CodeFileSnapshot]
    public var nxShortcuts: [NXShortcut]

    public init(tools: [ToolSnapshot] = [], customMaterials: [CustomMaterialSnapshot] = [], book: CutMaterialBook = CutMaterialBook(),
                machines: [MachineProfile] = [], manufacturers: [String] = [], codes: [CodeFileSnapshot] = [], nxShortcuts: [NXShortcut] = []) {
        self.tools = tools
        self.customMaterials = customMaterials
        self.book = book
        self.machines = machines
        self.manufacturers = manufacturers
        self.codes = codes
        self.nxShortcuts = nxShortcuts
    }

    public var materialList: [CutMaterialEntry] { book.materials.map { CutMaterialEntry(id: $0.id, values: $0.values) } }
}

// MARK: - Lists to pick from

/// One row on an export or import list.
public struct TransferItem: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var section: String
    public var trailing = ""
    public var isFavorite = false
    /// A material whose values were changed from the ones that came with the app, or one the user made.
    public var isEdited = false

    public func matches(_ query: String) -> Bool {
        let needle = LibraryText.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return needle.isEmpty || LibraryText.normalize([title, detail, section, trailing].joined(separator: "\n")).contains(needle)
    }
}

enum TransferItems {
    static func tool(_ tool: ToolSnapshot, id: String, unit: UnitSystem) -> TransferItem {
        TransferItem(id: id, title: tool.name.isEmpty ? "Untitled" : tool.name, detail: LibraryText.subtitle(for: tool, unit: unit),
                     section: tool.type.sectionTitle, trailing: tool.toolNumber.isEmpty ? "" : "T\(tool.toolNumber)", isFavorite: tool.isFavorite)
    }

    static func material(_ entry: CutMaterialEntry, id: String, unit: UnitSystem, edited: Bool = false) -> TransferItem {
        let speed = ShopFormat.surface(entry.values.millCarbideSFM, unit: unit, locale: Locale(identifier: "en_US_POSIX"))
        let parts = ["\(speed) \(unit == .inch ? "sfm" : "m/min") carbide", entry.values.hardness, edited ? "Edited" : ""]
        return TransferItem(id: id, title: entry.values.name, detail: parts.filter { !$0.isEmpty }.joined(separator: " · "),
                            section: entry.values.group, isEdited: edited)
    }

    static func machine(_ machine: MachineProfile, id: String) -> TransferItem {
        let rpm = machine.limits.maxRPM > 0 ? "\(BackupCodec.number(machine.limits.maxRPM)) rpm" : ""
        return TransferItem(id: id, title: machine.name.isEmpty ? "Untitled machine" : machine.name,
                            detail: [machine.type.title, rpm, machine.spindleTaper].filter { !$0.isEmpty }.joined(separator: " · "), section: "Machines")
    }

    static func manufacturer(_ name: String, id: String) -> TransferItem {
        TransferItem(id: id, title: name, detail: "", section: "Manufacturers")
    }

    static func code(_ file: CodeFileSnapshot, id: String) -> TransferItem {
        TransferItem(id: id, title: file.kind.listTitle, detail: "\(file.rows.count) \(file.kind.countWord)", section: "Files")
    }

    static func shortcut(_ shortcut: NXShortcut, id: String) -> TransferItem {
        TransferItem(id: id, title: shortcut.command, detail: shortcut.keys, section: shortcut.groupTitle)
    }
}

public extension CodeKind {
    /// The name on file lists: "G codes".
    var listTitle: String {
        switch self {
        case .gCode: return "G codes"
        case .mCode: return "M codes"
        case .probe: return "Probe codes"
        case .parameter: return "Parameters"
        case .macro, .variable: return title
        }
    }

    var countWord: String { self == .macro || self == .variable || self == .parameter ? "items" : "codes" }
}

// MARK: - Export

public enum DataExport {
    /// What can be exported in one category, in the order the app lists it.
    public static func items(_ category: DataCategory, in state: TransferState, unit: UnitSystem = .inch) -> [TransferItem] {
        switch category {
        case .tools:
            return ToolType.allCases.flatMap { type in
                LibraryText.sorted(state.tools.filter { $0.type == type }, by: .name).map { TransferItems.tool($0, id: $0.id.uuidString, unit: unit) }
            }
        case .materials:
            return state.book.materials.map {
                TransferItems.material(CutMaterialEntry(id: $0.id, values: $0.values), id: $0.id, unit: unit, edited: $0.isModified || $0.isCustom)
            }
        case .machines: return state.machines.map { TransferItems.machine($0, id: $0.id) }
        case .manufacturers: return state.manufacturers.map { TransferItems.manufacturer($0, id: $0) }
        case .codes(let machine): return state.codes.filter { $0.machine == machine }.map { TransferItems.code($0, id: $0.kind.rawValue) }
        case .nxShortcuts: return state.nxShortcuts.map { TransferItems.shortcut($0, id: $0.id.uuidString) }
        }
    }

    /// The picked items as one document. A category with nothing picked is left out.
    public static func snapshot(_ state: TransferState, picks: [DataCategory: Set<String>], exportedAt: String, unit: UnitSystem = .inch) -> LibrarySnapshot {
        func picked<T>(_ category: DataCategory, _ all: [T], _ id: (T) -> String) -> [T]? {
            guard let ids = picks[category], !ids.isEmpty else { return nil }
            return all.filter { ids.contains(id($0)) }
        }
        let names = Dictionary(state.machines.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        var tools = picked(.tools, state.tools) { $0.id.uuidString } ?? []
        for t in tools.indices {
            for m in tools[t].materials.indices { tools[t].materials[m].machineName = names[tools[t].materials[m].machineID] ?? "" }
        }
        let codes = state.codes.filter { picks[.codes($0.machine)]?.contains($0.kind.rawValue) == true }
        return LibrarySnapshot(
            exportedAt: exportedAt, defaultUnit: unit,
            customMaterials: tools.isEmpty ? [] : state.customMaterials, tools: tools,
            machines: picked(.machines, state.machines) { $0.id },
            manufacturers: picked(.manufacturers, state.manufacturers) { $0 },
            materialList: picked(.materials, state.materialList) { $0.id },
            codes: codes.isEmpty ? nil : codes,
            nxShortcuts: picked(.nxShortcuts, state.nxShortcuts) { $0.id.uuidString }
        )
    }

    /// One CSV per category, and one per code file, by file name. They start with a mark that lets Excel read ° and × right.
    public static func csvFiles(_ snapshot: LibrarySnapshot) -> [(name: String, text: String)] {
        var files: [(name: String, text: String)] = []
        if !snapshot.tools.isEmpty { files.append(("MyTools.csv", TransferCSV.tools(snapshot.tools))) }
        if let list = snapshot.materialList { files.append(("Materials.csv", TransferCSV.materials(list))) }
        if let list = snapshot.machines { files.append(("Machines.csv", TransferCSV.machines(list))) }
        if let list = snapshot.manufacturers { files.append(("Manufacturers.csv", TransferCSV.text([["Name"]] + list.map { [$0] }))) }
        for file in snapshot.codes ?? [] { files.append(("\(file.machine)_\(file.kind.fileName).csv", file.csv)) }
        if let list = snapshot.nxShortcuts { files.append(("NXShortcuts.csv", NXShortcutList.csv(list))) }
        return files.map { ($0.name, "\u{feff}" + $0.text) }
    }
}

// MARK: - Comparing

/// An item's values as text, so a number Excel rounded in its last digit still counts as the same.
struct TransferFields: Equatable {
    var list: [(label: String, value: String)] = []

    static func == (a: TransferFields, b: TransferFields) -> Bool {
        a.list.count == b.list.count && zip(a.list, b.list).allSatisfy { $0.label == $1.label && $0.value == $1.value }
    }

    mutating func add(_ label: String, _ value: String) {
        list.append((label, value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\r\n", with: "\n")))
    }

    mutating func add(_ label: String, _ value: Double) { list.append((label, Self.number(value))) }

    static func number(_ value: Double) -> String {
        value == 0 ? "" : String(format: "%.9g", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    /// The first differences in a few words: ("T number 3, 2 materials", "T number 1, 3 materials").
    func difference(from file: TransferFields, limit: Int = 2) -> (mine: String, file: String) {
        var labels = list.map(\.label)
        for entry in file.list where !labels.contains(entry.label) { labels.append(entry.label) }
        let a = Dictionary(list.map { ($0.label, $0.value) }, uniquingKeysWith: { x, _ in x })
        let b = Dictionary(file.list.map { ($0.label, $0.value) }, uniquingKeysWith: { x, _ in x })
        let changed = labels.filter { (a[$0] ?? "") != (b[$0] ?? "") }
        func words(_ values: [String: String]) -> String {
            var parts = changed.prefix(limit).map { label -> String in
                let value = (values[label] ?? "").replacingOccurrences(of: "\n", with: " ")
                let short = value.count > 28 ? value.prefix(27) + "…" : value[...]
                return "\(label) \(short.isEmpty ? "blank" : String(short))"
            }
            if changed.count > limit { parts.append("\(changed.count - limit) more") }
            return parts.joined(separator: ", ")
        }
        return (words(a), words(b))
    }

    static func of(_ tool: ToolSnapshot) -> TransferFields {
        var f = TransferFields()
        f.add("Name", tool.name)
        f.add("T number", tool.toolNumber)
        f.add("Type", tool.type.title)
        f.add("Manufacturer", tool.maker)
        f.add("Tool material", tool.toolMaterial.title)
        f.add("Diameter", tool.diameterInches)
        f.add("Flutes", Double(tool.fluteCount))
        f.add("Point angle", tool.pointAngleDegrees)
        f.add("Coating", tool.coating)
        f.add("Thread", tool.threadName)
        f.add("Major diameter", tool.majorDiameterInches)
        f.add("Pitch", tool.pitchInches)
        f.add("Thread %", tool.threadPercent)
        for key in tool.specs.numbers.keys.sorted() { f.add(ToolFieldKey(rawValue: key)?.title ?? key, tool.specs.numbers[key] ?? 0) }
        for key in tool.specs.texts.keys.sorted() { f.add(ToolFieldKey(rawValue: key)?.title ?? key, tool.specs.texts[key] ?? "") }
        f.add("Favorite", tool.isFavorite ? "yes" : "no")
        f.add("Notes", tool.notes)
        f.add("Materials", "\(tool.materials.count)")
        for (index, material) in tool.materials.enumerated() {
            let operation = ToolOperation(rawValue: material.operation)?.title ?? material.operation
            let title = "Material \(index + 1)"
            f.add(title, [material.name, operation, material.machineID].joined(separator: " "))
            f.add("\(material.name) SFM", material.surfaceFeetPerMinute)
            f.add("\(material.name) feed", material.chipInches)
            f.add("\(material.name) DOC", material.depthOfCutInches)
            f.add("\(material.name) WOC", material.widthOfCutInches)
            f.add("\(material.name) peck", material.peckInches)
            f.add("\(material.name) thread %", material.threadPercent ?? 0)
            f.add("\(material.name) notes", material.notes)
        }
        return f
    }

    static func of(_ entry: CutMaterialEntry) -> TransferFields {
        var f = TransferFields()
        f.add("Name", entry.values.name)
        f.add("Group", entry.values.group)
        f.add("Hardness", entry.values.hardness)
        for (column, field) in TransferCSV.materialNumbers { f.add(column, entry.values[field]) }
        f.add("Notes", entry.values.notes)
        return f
    }

    static func of(_ machine: MachineProfile) -> TransferFields {
        var f = TransferFields()
        f.add("Name", machine.name)
        f.add("Type", machine.type.title)
        f.add("Spindle taper", machine.spindleTaper)
        for (column, path) in TransferCSV.machineNumbers { f.add(column, machine[keyPath: path]) }
        f.add("Notes", machine.notes)
        return f
    }

    static func of(_ shortcut: NXShortcut) -> TransferFields {
        var f = TransferFields()
        f.add("Keys", shortcut.keys)
        f.add("Command", shortcut.command)
        f.add("Group", shortcut.groupTitle)
        f.add("Notes", shortcut.notes)
        return f
    }
}

// MARK: - Import

public enum ImportStatus: Equatable, Sendable { case new, different, same }

public enum ImportChoice: String, CaseIterable, Sendable, Identifiable {
    case useFile, keepMine, keepBoth
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .useFile: return "Use the file"
        case .keepMine: return "Keep mine"
        case .keepBoth: return "Keep both"
        }
    }
}

public struct ImportItem: Identifiable, Equatable, Sendable {
    public var item: TransferItem
    public var status: ImportStatus
    /// For a different item: what this phone has, and what the file has.
    public var mine = ""
    public var file = ""
    /// Position in the file's list, and in the phone's list when it is already there.
    var fileIndex: Int
    var localIndex: Int?
    public var id: String { item.id }
}

public struct ImportCategoryPlan: Identifiable, Equatable, Sendable {
    public var category: DataCategory
    public var items: [ImportItem]
    /// What the phone has in this category that the file does not. Never code files or built-in materials.
    public var missing: [TransferItem]
    public var id: String { category.id }

    public init(category: DataCategory, items: [ImportItem], missing: [TransferItem]) {
        self.category = category
        self.items = items
        self.missing = missing
    }

    public func count(_ status: ImportStatus) -> Int { items.filter { $0.status == status }.count }
}

/// What the user picked on the import screens.
public struct ImportDecisions: Equatable, Sendable {
    public var included: Set<DataCategory> = []
    /// Items turned off, by category.
    public var off: [DataCategory: Set<String>] = [:]
    /// For items already on the phone with other values.
    public var choice = ImportChoice.useFile
    /// Items with their own choice.
    public var choices: [DataCategory: [String: ImportChoice]] = [:]
    public var removeMissing = false

    public init() {}

    public func choice(_ category: DataCategory, _ item: ImportItem) -> ImportChoice { choices[category]?[item.id] ?? choice }

    public func isOn(_ category: DataCategory, _ item: ImportItem) -> Bool {
        item.status != .same && included.contains(category) && off[category]?.contains(item.id) != true
    }

    /// True when importing would change something for this item.
    public func changes(_ category: DataCategory, _ item: ImportItem) -> Bool {
        isOn(category, item) && (item.status == .new || choice(category, item) != .keepMine)
    }

    public func changeCount(_ plan: ImportCategoryPlan) -> Int {
        guard included.contains(plan.category) else { return 0 }
        return plan.items.filter { changes(plan.category, $0) }.count + removalCount(plan)
    }

    public func removalCount(_ plan: ImportCategoryPlan) -> Int {
        removeMissing && included.contains(plan.category) ? plan.missing.count : 0
    }
}

public struct ImportCategoryResult: Equatable, Sendable, Identifiable {
    public var category: DataCategory
    public var added = 0
    public var replaced = 0
    public var removed = 0
    /// Already on the phone with the same values.
    public var same = 0
    /// In the file, but turned off or kept as they were.
    public var skipped = 0
    public var included = true
    public var id: String { category.id }
    public var changes: Int { added + replaced + removed }
}

public enum DataImport {
    /// The items of `incoming` and the phone's item each one stands for. Every phone item is used once;
    /// earlier rules win.
    static func match<T>(_ incoming: [T], _ local: [T], _ rules: [(T, T) -> Bool]) -> [Int?] {
        var result = [Int?](repeating: nil, count: incoming.count)
        var used = Set<Int>()
        for rule in rules {
            for i in incoming.indices where result[i] == nil {
                if let j = local.indices.first(where: { !used.contains($0) && rule(incoming[i], local[$0]) }) {
                    result[i] = j
                    used.insert(j)
                }
            }
        }
        return result
    }

    static func sameName(_ a: String, _ b: String) -> Bool {
        let x = a.trimmingCharacters(in: .whitespacesAndNewlines), y = b.trimmingCharacters(in: .whitespacesAndNewlines)
        return !x.isEmpty && x.caseInsensitiveCompare(y) == .orderedSame
    }

    private static func matchMachines(_ a: [MachineProfile], _ b: [MachineProfile]) -> [Int?] {
        match(a, b, [{ $0.id == $1.id }, { sameName($0.name, $1.name) }])
    }

    private static func matchMaterials(_ a: [CutMaterialEntry], _ b: [CutMaterialEntry]) -> [Int?] {
        match(a, b, [{ $0.id == $1.id }, { sameName($0.values.name, $1.values.name) }])
    }

    private static func matchShortcuts(_ a: [NXShortcut], _ b: [NXShortcut]) -> [Int?] {
        match(a, b, [
            { $0.id == $1.id },
            { TransferFields.of($0) == TransferFields.of($1) },
            { sameName($0.command, $1.command) && $0.groupTitle.caseInsensitiveCompare($1.groupTitle) == .orderedSame },
        ])
    }

    /// Points the file's tools at this phone's own copy of a machine or material that goes by another id here.
    /// A machine this phone does not have keeps its id, so it works once the machine is added.
    static func linked(_ incoming: LibrarySnapshot, to state: TransferState) -> LibrarySnapshot {
        var result = incoming
        let machines = incoming.machines ?? [], materials = incoming.materialList ?? []
        var machineIDs: [String: String] = [:], materialIDs: [String: String] = [:]
        for (i, j) in matchMachines(machines, state.machines).enumerated() { if let j { machineIDs[machines[i].id] = state.machines[j].id } }
        let list = state.materialList
        for (i, j) in matchMaterials(materials, list).enumerated() { if let j { materialIDs[materials[i].id] = list[j].id } }
        for t in result.tools.indices {
            for m in result.tools[t].materials.indices {
                let row = result.tools[t].materials[m]
                var id = machineIDs[row.machineID] ?? row.machineID
                if !row.machineName.isEmpty, !state.machines.contains(where: { $0.id == id }), !machines.contains(where: { $0.id == id }) {
                    id = state.machines.first { sameName($0.name, row.machineName) }?.id
                        ?? machines.first { sameName($0.name, row.machineName) }?.id ?? id
                }
                result.tools[t].materials[m].machineID = id
                result.tools[t].materials[m].machineName = ""
                result.tools[t].materials[m].sourceID = materialIDs[row.sourceID] ?? row.sourceID
            }
        }
        return result
    }

    private static func build<T>(_ category: DataCategory, _ incoming: [T], _ local: [T], _ matches: [Int?], removable: (T) -> Bool = { _ in true },
                                 item: (T, String) -> TransferItem, fields: (T) -> TransferFields,
                                 difference: ((T, T) -> (mine: String, file: String))? = nil) -> ImportCategoryPlan? {
        guard !incoming.isEmpty else { return nil }
        let items = incoming.indices.map { i -> ImportItem in
            let row = item(incoming[i], "\(i)")
            guard let j = matches[i] else { return ImportItem(item: row, status: .new, fileIndex: i, localIndex: nil) }
            let mine = fields(local[j]), file = fields(incoming[i])
            if mine == file { return ImportItem(item: row, status: .same, fileIndex: i, localIndex: j) }
            let words = difference?(local[j], incoming[i]) ?? mine.difference(from: file)
            return ImportItem(item: row, status: .different, mine: words.mine, file: words.file, fileIndex: i, localIndex: j)
        }
        let used = Set(matches.compactMap { $0 })
        let missing = local.indices.filter { !used.contains($0) && removable(local[$0]) }.map { item(local[$0], "\($0)") }
        return ImportCategoryPlan(category: category, items: items, missing: missing)
    }

    private static func codeFields(_ file: CodeFileSnapshot) -> TransferFields {
        var f = TransferFields()
        for row in file.rows {
            f.add(row.first ?? "", zip(file.columns, row).filter { !$0.1.isEmpty }.map { "\($0.0)=\($0.1)" }.joined(separator: "\u{1f}"))
        }
        return f
    }

    private static func codeDifference(_ mine: CodeFileSnapshot, _ file: CodeFileSnapshot) -> (mine: String, file: String) {
        let old = Set(codeFields(mine).list.map { $0.label + "\u{1e}" + $0.value })
        let changed = codeFields(file).list.filter { !old.contains($0.label + "\u{1e}" + $0.value) }.count
        let word = file.kind.countWord
        return ("\(mine.rows.count) \(word)", "\(file.rows.count) \(word), \(changed) new or changed")
    }

    /// Compares a file with the phone. `incoming` is what `TransferReader` returns.
    public static func plan(_ incoming: LibrarySnapshot, state: TransferState, unit: UnitSystem = .inch) -> [ImportCategoryPlan] {
        let file = linked(incoming, to: state)
        var plans: [ImportCategoryPlan?] = []
        plans.append(build(.tools, file.tools, state.tools, match(file.tools, state.tools, [{ $0.id == $1.id }]),
                           item: { TransferItems.tool($0, id: $1, unit: unit) }, fields: TransferFields.of))
        let materials = file.materialList ?? [], list = state.materialList
        plans.append(build(.materials, materials, list, matchMaterials(materials, list), removable: { CutMaterialLibrary.preset(id: $0.id) == nil },
                           item: { TransferItems.material($0, id: $1, unit: unit) }, fields: TransferFields.of))
        let machines = file.machines ?? []
        plans.append(build(.machines, machines, state.machines, matchMachines(machines, state.machines),
                           item: { TransferItems.machine($0, id: $1) }, fields: TransferFields.of))
        let makers = ManufacturerList.normalized(file.manufacturers ?? [])
        plans.append(build(.manufacturers, makers, state.manufacturers, match(makers, state.manufacturers, [sameName]),
                           item: { TransferItems.manufacturer($0, id: $1) }, fields: { name in var f = TransferFields(); f.add("Name", name.lowercased()); return f }))
        var seen: [String] = []
        for code in file.codes ?? [] where !seen.contains(code.machine) { seen.append(code.machine) }
        for machine in seen {
            let codes = (file.codes ?? []).filter { $0.machine == machine }, local = state.codes.filter { $0.machine == machine }
            plans.append(build(.codes(machine), codes, local, match(codes, local, [{ $0.key == $1.key }]), removable: { _ in false },
                               item: { TransferItems.code($0, id: $1) }, fields: codeFields, difference: codeDifference))
        }
        let shortcuts = file.nxShortcuts ?? []
        plans.append(build(.nxShortcuts, shortcuts, state.nxShortcuts, matchShortcuts(shortcuts, state.nxShortcuts),
                           item: { TransferItems.shortcut($0, id: $1) }, fields: TransferFields.of))
        return plans.compactMap { $0 }
    }

    /// Everything on, except categories where the file has nothing new.
    public static func startingDecisions(_ plans: [ImportCategoryPlan]) -> ImportDecisions {
        var decisions = ImportDecisions()
        decisions.included = Set(plans.filter { $0.count(.same) < $0.items.count }.map(\.category))
        return decisions
    }

    private static func merge<T>(_ plan: ImportCategoryPlan, _ decisions: ImportDecisions, file: [T], local: [T],
                                 removable: (T) -> Bool = { _ in true }, replace: (T, T) -> T, copy: (T) -> T, add: (T) -> T = { $0 }) -> (list: [T], result: ImportCategoryResult) {
        var result = ImportCategoryResult(category: plan.category, included: decisions.included.contains(plan.category))
        var list: [T?] = local
        var added: [T] = []
        for item in plan.items {
            if item.status == .same { result.same += 1; continue }
            guard decisions.changes(plan.category, item) else { result.skipped += 1; continue }
            let value = file[item.fileIndex]
            if let j = item.localIndex {
                if decisions.choice(plan.category, item) == .keepBoth {
                    added.append(copy(value))
                    result.added += 1
                } else {
                    list[j] = replace(value, local[j])
                    result.replaced += 1
                }
            } else {
                added.append(add(value))
                result.added += 1
            }
        }
        if decisions.removalCount(plan) > 0 {
            let used = Set(plan.items.compactMap(\.localIndex))
            for j in local.indices where !used.contains(j) && removable(local[j]) {
                list[j] = nil
                result.removed += 1
            }
        }
        return (list.compactMap { $0 } + added, result)
    }

    static let copySuffix = " (from file)"

    /// Carries out the picks. `plans` must come from the same `incoming` and `state`.
    public static func apply(_ incoming: LibrarySnapshot, to state: TransferState, plans: [ImportCategoryPlan],
                             decisions: ImportDecisions) -> (state: TransferState, results: [ImportCategoryResult]) {
        let file = linked(incoming, to: state)
        var next = state
        var results: [ImportCategoryResult] = []
        for plan in plans {
            switch plan.category {
            case .tools:
                let merged = merge(plan, decisions, file: file.tools, local: state.tools, replace: { new, _ in new }, copy: { tool in
                    var tool = tool
                    tool.id = UUID()
                    tool.name += copySuffix
                    for i in tool.materials.indices { tool.materials[i].id = UUID() }
                    return tool
                })
                next.tools = merged.list
                results.append(merged.result)
                if merged.result.changes > 0 { next.customMaterials = LibraryMerge.mergeMaterials(state.customMaterials, file.customMaterials) }
            case .materials:
                let local = state.materialList
                let merged = merge(plan, decisions, file: file.materialList ?? [], local: local, removable: { CutMaterialLibrary.preset(id: $0.id) == nil },
                                   replace: { CutMaterialEntry(id: $1.id, values: $0.values) }, copy: { entry in
                    var entry = entry
                    entry.id = "custom-" + UUID().uuidString
                    entry.values.name += copySuffix
                    return entry
                })
                let kept = Set(merged.list.map(\.id))
                next.book.customs.removeAll { !kept.contains($0.id) }
                for entry in merged.list {
                    if let mine = state.book.material(id: entry.id) {
                        if mine.values != entry.values { next.book.set(entry.values, for: entry.id) }
                    } else {
                        next.book.customs.append(CustomCutMaterial(id: entry.id, values: entry.values))
                    }
                }
                results.append(merged.result)
            case .machines:
                let merged = merge(plan, decisions, file: file.machines ?? [], local: state.machines, replace: { new, old in
                    var new = new
                    new.id = old.id
                    return new
                }, copy: { machine in
                    var machine = machine
                    machine.id = UUID().uuidString
                    machine.name += copySuffix
                    return machine
                })
                next.machines = merged.list
                results.append(merged.result)
            case .manufacturers:
                let merged = merge(plan, decisions, file: ManufacturerList.normalized(file.manufacturers ?? []), local: state.manufacturers, replace: { new, _ in new }, copy: { $0 })
                next.manufacturers = ManufacturerList.normalized(merged.list)
                results.append(merged.result)
            case .codes(let machine):
                let merged = merge(plan, decisions, file: (file.codes ?? []).filter { $0.machine == machine },
                                   local: state.codes.filter { $0.machine == machine }, replace: { new, _ in new }, copy: { $0 })
                next.codes = next.codes.filter { $0.machine != machine } + merged.list
                results.append(merged.result)
            case .nxShortcuts:
                let merged = merge(plan, decisions, file: file.nxShortcuts ?? [], local: state.nxShortcuts, replace: { new, old in
                    var new = new
                    new.id = old.id
                    return new
                }, copy: { shortcut in
                    var shortcut = shortcut
                    shortcut.id = UUID()
                    return shortcut
                })
                next.nxShortcuts = merged.list
                results.append(merged.result)
            }
        }
        return (next, results)
    }
}
