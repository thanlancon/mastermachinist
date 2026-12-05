import Foundation

public struct MaterialOption: Equatable, Sendable, Identifiable {
    public var group: String
    public var name: String
    public var id: String { group + "|" + name }

    public init(group: String, name: String) {
        self.group = group
        self.name = name
    }
}

public enum MaterialCatalog {
    public static let groupOrder = [
        "Aluminum", "Steels", "Stainless", "Titanium", "Inconel", "Plastics", "Custom",
    ]

    public static let presets: [MaterialOption] = [
        MaterialOption(group: "Aluminum", name: "Aluminum 6061"),
        MaterialOption(group: "Aluminum", name: "Aluminum 7075"),
        MaterialOption(group: "Aluminum", name: "Aluminum 2024"),
        MaterialOption(group: "Aluminum", name: "Cast aluminum"),
        MaterialOption(group: "Steels", name: "1018 steel"),
        MaterialOption(group: "Steels", name: "4140 steel"),
        MaterialOption(group: "Steels", name: "Tool steel"),
        MaterialOption(group: "Stainless", name: "303 stainless"),
        MaterialOption(group: "Stainless", name: "304 stainless"),
        MaterialOption(group: "Stainless", name: "316 stainless"),
        MaterialOption(group: "Stainless", name: "17-4 stainless"),
        MaterialOption(group: "Titanium", name: "Titanium Grade 2"),
        MaterialOption(group: "Titanium", name: "Ti-6Al-4V"),
        MaterialOption(group: "Inconel", name: "Inconel 718"),
        MaterialOption(group: "Inconel", name: "Inconel 625"),
        MaterialOption(group: "Plastics", name: "Delrin / acetal"),
        MaterialOption(group: "Plastics", name: "Nylon"),
        MaterialOption(group: "Plastics", name: "Polycarbonate"),
        MaterialOption(group: "Plastics", name: "Acrylic"),
    ]

    public static let coatings = ["Uncoated", "TiN", "TiAlN", "AlTiN", "DLC"]
    public static let pointAngles = [118.0, 135.0]

    public static func options(custom: [CustomMaterialSnapshot]) -> [MaterialOption] {
        var seen = Set(presets.map(\.id))
        var all = presets
        for item in custom {
            let option = MaterialOption(group: item.group.isEmpty ? "Custom" : item.group, name: item.name)
            if seen.insert(option.id).inserted {
                all.append(option)
            }
        }
        return all
    }
}

public struct CustomMaterialSnapshot: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var group: String
    public var name: String

    public init(id: UUID, group: String, name: String) {
        self.id = id
        self.group = group
        self.name = name
    }
}

public struct MaterialSnapshot: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var group: String
    public var surfaceFeetPerMinute: Double
    public var chipInches: Double
    public var notes: String
    public var sortIndex: Int
    /// A tap's drill for this material only, chosen from the drill list. Nil uses the tool's cut drill.
    /// Optional so backups written before 1.3 still read.
    public var drillInches: Double?
    public var drillName: String?

    public init(
        id: UUID,
        name: String,
        group: String = "",
        surfaceFeetPerMinute: Double = 0,
        chipInches: Double = 0,
        notes: String = "",
        sortIndex: Int = 0,
        drillInches: Double? = nil,
        drillName: String? = nil
    ) {
        self.id = id
        self.name = name
        self.group = group
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chipInches = chipInches
        self.notes = notes
        self.sortIndex = sortIndex
        self.drillInches = drillInches
        self.drillName = drillName
    }
}

public struct ToolSnapshot: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: ToolKind
    public var name: String
    public var toolNumber: String
    public var maker: String
    public var notes: String
    public var isFavorite: Bool
    public var unitOverride: UnitSystem?
    public var diameterInches: Double
    public var fluteCount: Int
    public var coating: String
    public var depthOfCutInches: Double
    public var widthOfCutInches: Double
    public var pointAngleDegrees: Double
    public var peckInches: Double
    public var threadDesignation: String
    public var threadsPerInch: Double
    public var pitchInches: Double
    public var majorDiameterInches: Double
    public var includesCut: Bool
    public var includesForm: Bool
    public var cutDrillInches: Double?
    public var cutDrillName: String
    public var formDrillInches: Double?
    public var formDrillName: String
    public var createdAt: String
    public var updatedAt: String
    public var materials: [MaterialSnapshot]

    public init(
        id: UUID,
        kind: ToolKind,
        name: String,
        toolNumber: String = "",
        maker: String = "",
        notes: String = "",
        isFavorite: Bool = false,
        unitOverride: UnitSystem? = nil,
        diameterInches: Double = 0,
        fluteCount: Int = 0,
        coating: String = "",
        depthOfCutInches: Double = 0,
        widthOfCutInches: Double = 0,
        pointAngleDegrees: Double = 118,
        peckInches: Double = 0,
        threadDesignation: String = "",
        threadsPerInch: Double = 0,
        pitchInches: Double = 0,
        majorDiameterInches: Double = 0,
        includesCut: Bool = false,
        includesForm: Bool = false,
        cutDrillInches: Double? = nil,
        cutDrillName: String = "",
        formDrillInches: Double? = nil,
        formDrillName: String = "",
        createdAt: String = "",
        updatedAt: String = "",
        materials: [MaterialSnapshot] = []
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.toolNumber = toolNumber
        self.maker = maker
        self.notes = notes
        self.isFavorite = isFavorite
        self.unitOverride = unitOverride
        self.diameterInches = diameterInches
        self.fluteCount = fluteCount
        self.coating = coating
        self.depthOfCutInches = depthOfCutInches
        self.widthOfCutInches = widthOfCutInches
        self.pointAngleDegrees = pointAngleDegrees
        self.peckInches = peckInches
        self.threadDesignation = threadDesignation
        self.threadsPerInch = threadsPerInch
        self.pitchInches = pitchInches
        self.majorDiameterInches = majorDiameterInches
        self.includesCut = includesCut
        self.includesForm = includesForm
        self.cutDrillInches = cutDrillInches
        self.cutDrillName = cutDrillName
        self.formDrillInches = formDrillInches
        self.formDrillName = formDrillName
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.materials = materials
    }

    public var cuttingDiameterInches: Double {
        kind == .tap ? majorDiameterInches : diameterInches
    }
}

public struct LibrarySnapshot: Codable, Equatable, Sendable {
    public static let formatID = "mastermachinist.library"
    public static let formatVersion = 1

    public var format: String
    public var version: Int
    public var exportedAt: String?
    public var defaultUnit: UnitSystem
    public var customMaterials: [CustomMaterialSnapshot]
    public var tools: [ToolSnapshot]
    public var chart: ChartSnapshot

    public init(
        format: String = LibrarySnapshot.formatID,
        version: Int = LibrarySnapshot.formatVersion,
        exportedAt: String? = nil,
        defaultUnit: UnitSystem = .inch,
        customMaterials: [CustomMaterialSnapshot] = [],
        tools: [ToolSnapshot] = [],
        chart: ChartSnapshot = .empty
    ) {
        self.format = format
        self.version = version
        self.exportedAt = exportedAt
        self.defaultUnit = defaultUnit
        self.customMaterials = customMaterials
        self.tools = tools
        self.chart = chart
    }

    public static let empty = LibrarySnapshot()
}

public enum ImportMode: String, Codable, Sendable {
    case merge
    case replace
}

public enum LibraryMerge {
    public static func apply(
        existing: LibrarySnapshot,
        incoming: LibrarySnapshot,
        mode: ImportMode
    ) -> LibrarySnapshot {
        switch mode {
        case .replace:
            var replaced = incoming
            replaced.format = LibrarySnapshot.formatID
            replaced.version = LibrarySnapshot.formatVersion
            return replaced
        case .merge:
            var merged = existing
            merged.format = LibrarySnapshot.formatID
            merged.version = LibrarySnapshot.formatVersion
            merged.customMaterials = mergeMaterials(existing.customMaterials, incoming.customMaterials)
            merged.tools = mergeTools(existing.tools, incoming.tools)
            merged.chart = mergeChart(existing.chart, incoming.chart)
            return merged
        }
    }

    static func mergeMaterials(
        _ existing: [CustomMaterialSnapshot],
        _ incoming: [CustomMaterialSnapshot]
    ) -> [CustomMaterialSnapshot] {
        var result = existing
        for item in incoming {
            if result.contains(where: { $0.id == item.id }) {
                continue
            }
            let key = (item.group + "|" + item.name).lowercased()
            if result.contains(where: { ($0.group + "|" + $0.name).lowercased() == key }) {
                continue
            }
            result.append(item)
        }
        return result
    }

    static func mergeTools(_ existing: [ToolSnapshot], _ incoming: [ToolSnapshot]) -> [ToolSnapshot] {
        var result = existing
        for tool in incoming {
            if result.contains(where: { $0.id == tool.id }) {
                continue
            }
            result.append(tool)
        }
        return result
    }

    static func mergeChart(_ existing: ChartSnapshot, _ incoming: ChartSnapshot) -> ChartSnapshot {
        var hidden = existing.hiddenIDs
        for id in incoming.hiddenIDs where !hidden.contains(id) {
            hidden.append(id)
        }
        var overrides = existing.overrides
        for override in incoming.overrides where !overrides.contains(where: { $0.id == override.id }) {
            overrides.append(override)
        }
        var custom = existing.customRows
        for row in incoming.customRows where !custom.contains(where: { $0.id == row.id }) {
            custom.append(row)
        }
        return ChartSnapshot(hiddenIDs: hidden, overrides: overrides, customRows: custom)
    }
}

public enum LibraryText {
    public static func subtitle(for tool: ToolSnapshot) -> String {
        let count = tool.materials.count
        let materials = count == 1 ? "1 material" : "\(count) materials"
        switch tool.kind {
        case .endMill:
            return "End mill · \(materials)"
        case .drill:
            return "Drill · \(materials)"
        case .tap:
            let style: String
            if tool.includesCut && tool.includesForm {
                style = "Cut & form"
            } else if tool.includesForm {
                style = "Form"
            } else {
                style = "Cut"
            }
            return "\(style) · \(materials)"
        }
    }

    public static func matches(_ tool: ToolSnapshot, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        var parts = [
            tool.name, tool.toolNumber, tool.maker, tool.notes, tool.threadDesignation,
            tool.coating, tool.cutDrillName, tool.formDrillName,
        ]
        for material in tool.materials {
            parts.append(material.name)
            parts.append(material.group)
            parts.append(material.notes)
        }
        let blob = normalize(parts.joined(separator: "\n"))
        return blob.contains(normalize(trimmed))
    }

    public static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "×", with: "x")
            .replacingOccurrences(of: "*", with: "x")
            .replacingOccurrences(of: " ", with: "")
    }

    public static func duplicate(
        _ tool: ToolSnapshot,
        newToolID: UUID,
        newMaterialIDs: [UUID],
        now: String
    ) -> ToolSnapshot? {
        guard newMaterialIDs.count == tool.materials.count else { return nil }
        var copy = tool
        copy.id = newToolID
        copy.name = tool.name + " copy"
        copy.isFavorite = false
        copy.createdAt = now
        copy.updatedAt = now
        copy.materials = zip(tool.materials, newMaterialIDs).map { material, id in
            var copy = material
            copy.id = id
            return copy
        }
        return copy
    }

    public static func toolIssues(_ tool: ToolSnapshot) -> [String] {
        var issues: [String] = []
        if tool.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("Enter a name.")
        }
        switch tool.kind {
        case .endMill:
            if tool.diameterInches <= 0 { issues.append("Enter a diameter greater than zero.") }
            if tool.fluteCount < 1 { issues.append("Enter at least one flute.") }
        case .drill:
            if tool.diameterInches <= 0 { issues.append("Enter a diameter greater than zero.") }
        case .tap:
            if tool.majorDiameterInches <= 0 || tool.pitchInches <= 0 {
                issues.append("Enter the major diameter and pitch.")
            }
            if !tool.includesCut && !tool.includesForm {
                issues.append("Choose cut, form, or both.")
            }
        }
        return issues
    }

    public static func materialIssues(_ material: MaterialSnapshot) -> [String] {
        var issues: [String] = []
        if material.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("Enter a material.")
        }
        if material.surfaceFeetPerMinute < 0 || material.chipInches < 0 {
            issues.append("Speeds and feeds can't be negative.")
        }
        return issues
    }
}

public enum BackupError: Error, Equatable, CustomStringConvertible {
    case empty
    case unrecognizedFormat
    case unsupportedVersion(Int)
    case invalidDocument(String)

    public var description: String {
        switch self {
        case .empty:
            return "The file is empty."
        case .unrecognizedFormat:
            return "This file is not a MasterMachinist backup."
        case .unsupportedVersion(let version):
            return "This backup is version \(version), and this app reads version \(LibrarySnapshot.formatVersion)."
        case .invalidDocument(let message):
            return message
        }
    }
}

public enum BackupCodec {
    public static func encodeJSON(_ snapshot: LibrarySnapshot) throws -> Data {
        var copy = snapshot
        copy.format = LibrarySnapshot.formatID
        copy.version = LibrarySnapshot.formatVersion
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(copy)
    }

    public static func decode(data: Data) throws -> LibrarySnapshot {
        guard !data.isEmpty else { throw BackupError.empty }
        let prefix = String(data: data.prefix(128), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if prefix.hasPrefix("{") || prefix.hasPrefix("\u{feff}{") {
            return try decodeJSON(data)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw BackupError.unrecognizedFormat
        }
        return try decodeCSV(text)
    }

    public static func decodeJSON(_ data: Data) throws -> LibrarySnapshot {
        let decoder = JSONDecoder()
        let snapshot: LibrarySnapshot
        do {
            snapshot = try decoder.decode(LibrarySnapshot.self, from: data)
        } catch {
            throw BackupError.invalidDocument("The JSON backup could not be read.")
        }
        guard snapshot.format == LibrarySnapshot.formatID else { throw BackupError.unrecognizedFormat }
        guard snapshot.version == LibrarySnapshot.formatVersion else {
            throw BackupError.unsupportedVersion(snapshot.version)
        }
        return snapshot
    }

    public static let csvHeaders = [
        "record_type", "id", "kind", "name", "tool_number", "maker", "favorite", "unit_override",
        "diameter_in", "flutes", "coating", "doc_in", "woc_in", "point_angle_deg", "peck_in",
        "thread", "tpi", "pitch_in", "major_in", "includes_cut", "includes_form",
        "cut_drill_in", "cut_drill_name", "form_drill_in", "form_drill_name", "tool_notes",
        "material_id", "material", "material_group", "sfm", "chip_in", "material_notes", "sort_index",
        "created_at", "updated_at",
        "chart_series", "chart_style", "chart_designation", "chart_major_in", "chart_pitch_in",
        "chart_target_percent", "chart_drill_in", "chart_hidden", "chart_note", "chart_custom",
        "chart_drill_set", "default_unit", "material_drill_in", "material_drill_name",
    ]

    public static func encodeCSV(_ snapshot: LibrarySnapshot) -> String {
        var lines = ["# MasterMachinist CSV version 1. Lengths are inches. Surface speed is ft/min. Chip is inches per tooth, or inches per revolution for drills."]
        lines.append(csvHeaders.joined(separator: ","))
        var library = blankRow()
        library["record_type"] = "library"
        library["default_unit"] = snapshot.defaultUnit.rawValue
        lines.append(emit(library))
        for material in snapshot.customMaterials {
            var row = blankRow()
            row["record_type"] = "material"
            row["id"] = material.id.uuidString
            row["material"] = material.name
            row["material_group"] = material.group
            lines.append(emit(row))
        }
        for tool in snapshot.tools {
            let materials = tool.materials.isEmpty ? [nil] : tool.materials.map { Optional($0) }
            for material in materials {
                var row = toolRow(tool)
                if let material {
                    row["material_id"] = material.id.uuidString
                    row["material"] = material.name
                    row["material_group"] = material.group
                    row["sfm"] = number(material.surfaceFeetPerMinute)
                    row["chip_in"] = number(material.chipInches)
                    row["material_notes"] = material.notes
                    row["sort_index"] = String(material.sortIndex)
                    if let drill = material.drillInches {
                        row["material_drill_in"] = number(drill)
                        row["material_drill_name"] = material.drillName ?? ""
                    }
                }
                lines.append(emit(row))
            }
        }
        for id in snapshot.chart.hiddenIDs {
            var row = blankRow()
            row["record_type"] = "chart"
            row["id"] = id
            row["chart_hidden"] = "true"
            row["chart_custom"] = "false"
            lines.append(emit(row))
        }
        for override in snapshot.chart.overrides {
            var row = blankRow()
            row["record_type"] = "chart"
            row["id"] = override.id
            row["chart_custom"] = "false"
            row["chart_hidden"] = "false"
            if let target = override.targetPercent { row["chart_target_percent"] = number(target) }
            if let drill = override.drillInches { row["chart_drill_in"] = number(drill) }
            if let note = override.note { row["chart_note"] = note }
            lines.append(emit(row))
        }
        for custom in snapshot.chart.customRows {
            var row = blankRow()
            row["record_type"] = "chart"
            row["id"] = custom.id
            row["chart_custom"] = "true"
            row["chart_hidden"] = custom.isHidden ? "true" : "false"
            row["chart_series"] = custom.series.rawValue
            row["chart_style"] = custom.style.rawValue
            row["chart_designation"] = custom.designation
            row["chart_major_in"] = number(custom.majorInches)
            row["chart_pitch_in"] = number(custom.pitchInches)
            row["chart_target_percent"] = number(custom.targetPercent)
            if let drill = custom.drillInches { row["chart_drill_in"] = number(drill) }
            row["chart_note"] = custom.note
            row["chart_drill_set"] = custom.family.rawValue
            lines.append(emit(row))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func decodeCSV(_ text: String) throws -> LibrarySnapshot {
        let table = try CSVTable.parse(strippingBOM(text))
        guard table.headers.contains("record_type"), table.headers.contains("id") else {
            throw BackupError.invalidDocument("The CSV is missing the MasterMachinist header.")
        }
        var materials: [CustomMaterialSnapshot] = []
        var tools: [UUID: ToolSnapshot] = [:]
        var toolOrder: [UUID] = []
        var hidden: [String] = []
        var overrides: [ChartOverride] = []
        var customRows: [CustomChartRow] = []
        var defaultUnit: UnitSystem = .inch

        for row in table.rows {
            let type = row["record_type", default: ""].trimmingCharacters(in: .whitespaces)
            if type == "library" {
                if let unit = UnitSystem(rawValue: row["default_unit", default: ""]) {
                    defaultUnit = unit
                }
                continue
            }
            if type == "material" {
                guard let id = UUID(uuidString: row["id", default: ""]) else {
                    throw BackupError.invalidDocument("A material row has an invalid id.")
                }
                materials.append(CustomMaterialSnapshot(
                    id: id,
                    group: row["material_group", default: "Custom"],
                    name: row["material", default: ""]
                ))
                continue
            }
            if type == "chart" {
                let id = row["id", default: ""]
                guard !id.isEmpty else { throw BackupError.invalidDocument("A chart row is missing an id.") }
                if row["chart_custom", default: ""] == "true" {
                    guard
                        let series = ThreadSeries(rawValue: row["chart_series", default: ""]),
                        let style = TapStyle(rawValue: row["chart_style", default: ""]),
                        let family = DrillFamily(rawValue: row["chart_drill_set", default: ""])
                    else {
                        throw BackupError.invalidDocument("A custom chart row is missing its series or style.")
                    }
                    customRows.append(CustomChartRow(
                        id: id,
                        series: series,
                        style: style,
                        designation: row["chart_designation", default: ""],
                        majorInches: double(row["chart_major_in", default: ""]),
                        pitchInches: double(row["chart_pitch_in", default: ""]),
                        targetPercent: double(row["chart_target_percent", default: ""]),
                        drillInches: optionalDouble(row["chart_drill_in", default: ""]),
                        note: row["chart_note", default: ""],
                        family: family,
                        isHidden: row["chart_hidden", default: ""] == "true"
                    ))
                } else {
                    if row["chart_hidden", default: ""] == "true", !hidden.contains(id) {
                        hidden.append(id)
                    }
                    let target = optionalDouble(row["chart_target_percent", default: ""])
                    let drill = optionalDouble(row["chart_drill_in", default: ""])
                    let note = row["chart_note", default: ""]
                    if target != nil || drill != nil || !note.isEmpty {
                        overrides.append(ChartOverride(id: id, targetPercent: target, drillInches: drill, note: note.isEmpty ? nil : note))
                    }
                }
                continue
            }
            if type != "tool" { continue }
            guard let id = UUID(uuidString: row["id", default: ""]) else {
                throw BackupError.invalidDocument("A tool row has an invalid id.")
            }
            if tools[id] == nil {
                guard let kind = ToolKind(rawValue: row["kind", default: ""]) else {
                    throw BackupError.invalidDocument("A tool row has an unknown type.")
                }
                var tool = ToolSnapshot(id: id, kind: kind, name: row["name", default: ""])
                tool.toolNumber = row["tool_number", default: ""]
                tool.maker = row["maker", default: ""]
                tool.notes = row["tool_notes", default: ""]
                tool.isFavorite = row["favorite", default: ""] == "true"
                let unit = row["unit_override", default: ""]
                tool.unitOverride = unit.isEmpty ? nil : UnitSystem(rawValue: unit)
                tool.diameterInches = double(row["diameter_in", default: ""])
                tool.fluteCount = Int(row["flutes", default: ""]) ?? 0
                tool.coating = row["coating", default: ""]
                tool.depthOfCutInches = double(row["doc_in", default: ""])
                tool.widthOfCutInches = double(row["woc_in", default: ""])
                tool.pointAngleDegrees = double(row["point_angle_deg", default: ""])
                tool.peckInches = double(row["peck_in", default: ""])
                tool.threadDesignation = row["thread", default: ""]
                tool.threadsPerInch = double(row["tpi", default: ""])
                tool.pitchInches = double(row["pitch_in", default: ""])
                tool.majorDiameterInches = double(row["major_in", default: ""])
                tool.includesCut = row["includes_cut", default: ""] == "true"
                tool.includesForm = row["includes_form", default: ""] == "true"
                tool.cutDrillInches = optionalDouble(row["cut_drill_in", default: ""])
                tool.cutDrillName = row["cut_drill_name", default: ""]
                tool.formDrillInches = optionalDouble(row["form_drill_in", default: ""])
                tool.formDrillName = row["form_drill_name", default: ""]
                tool.createdAt = row["created_at", default: ""]
                tool.updatedAt = row["updated_at", default: ""]
                tools[id] = tool
                toolOrder.append(id)
            }
            if let materialID = UUID(uuidString: row["material_id", default: ""]),
               !row["material", default: ""].isEmpty || !row["material_id", default: ""].isEmpty {
                let material = MaterialSnapshot(
                    id: materialID,
                    name: row["material", default: ""],
                    group: row["material_group", default: ""],
                    surfaceFeetPerMinute: double(row["sfm", default: ""]),
                    chipInches: double(row["chip_in", default: ""]),
                    notes: row["material_notes", default: ""],
                    sortIndex: Int(row["sort_index", default: ""]) ?? 0,
                    drillInches: row["material_drill_in", default: ""].isEmpty ? nil : double(row["material_drill_in", default: ""]),
                    drillName: row["material_drill_in", default: ""].isEmpty ? nil : row["material_drill_name", default: ""]
                )
                tools[id]?.materials.append(material)
            }
        }
        let ordered = toolOrder.compactMap { tools[$0] }
        return LibrarySnapshot(
            defaultUnit: defaultUnit,
            customMaterials: materials,
            tools: ordered,
            chart: ChartSnapshot(hiddenIDs: hidden, overrides: overrides, customRows: customRows)
        )
    }

    static func strippingBOM(_ text: String) -> String {
        text.hasPrefix("\u{feff}") ? String(text.dropFirst()) : text
    }

    static func toolRow(_ tool: ToolSnapshot) -> [String: String] {
        var row = blankRow()
        row["record_type"] = "tool"
        row["id"] = tool.id.uuidString
        row["kind"] = tool.kind.rawValue
        row["name"] = tool.name
        row["tool_number"] = tool.toolNumber
        row["maker"] = tool.maker
        row["favorite"] = tool.isFavorite ? "true" : "false"
        row["unit_override"] = tool.unitOverride?.rawValue ?? ""
        row["diameter_in"] = number(tool.diameterInches)
        row["flutes"] = String(tool.fluteCount)
        row["coating"] = tool.coating
        row["doc_in"] = number(tool.depthOfCutInches)
        row["woc_in"] = number(tool.widthOfCutInches)
        row["point_angle_deg"] = number(tool.pointAngleDegrees)
        row["peck_in"] = number(tool.peckInches)
        row["thread"] = tool.threadDesignation
        row["tpi"] = number(tool.threadsPerInch)
        row["pitch_in"] = number(tool.pitchInches)
        row["major_in"] = number(tool.majorDiameterInches)
        row["includes_cut"] = tool.includesCut ? "true" : "false"
        row["includes_form"] = tool.includesForm ? "true" : "false"
        row["cut_drill_in"] = tool.cutDrillInches.map(number) ?? ""
        row["cut_drill_name"] = tool.cutDrillName
        row["form_drill_in"] = tool.formDrillInches.map(number) ?? ""
        row["form_drill_name"] = tool.formDrillName
        row["tool_notes"] = tool.notes
        row["created_at"] = tool.createdAt
        row["updated_at"] = tool.updatedAt
        return row
    }

    static func blankRow() -> [String: String] {
        Dictionary(uniqueKeysWithValues: csvHeaders.map { ($0, "") })
    }

    static func emit(_ row: [String: String]) -> String {
        csvHeaders.map { escape(row[$0] ?? "") }.joined(separator: ",")
    }

    static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    static func number(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        let posix = Locale(identifier: "en_US_POSIX")
        for digits in 0...17 {
            let text = String(format: "%.\(digits)f", locale: posix, value)
            guard let parsed = Double(text), parsed == value else { continue }
            guard text.contains(".") else { return text }
            var trimmed = text
            while trimmed.last == "0" { trimmed.removeLast() }
            if trimmed.last == "." { trimmed.removeLast() }
            return trimmed.isEmpty ? "0" : trimmed
        }
        return String(format: "%.17g", locale: posix, value)
    }

    static func double(_ text: String) -> Double {
        ShopFormat.parseDecimal(text, locale: csvLocale) ?? 0
    }

    static func optionalDouble(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        return ShopFormat.parseDecimal(trimmed, locale: csvLocale)
    }

    /// Exported numbers always use a dot decimal, independent of the phone's region.
    static let csvLocale = Locale(identifier: "en_US_POSIX")
}

enum CSVTable {
    struct Parsed {
        var headers: [String]
        var rows: [[String: String]]
    }

    static func parse(_ text: String) throws -> Parsed {
        let records = split(text)
        let content = records.filter { record in
            guard let first = record.first else { return false }
            return !first.trimmingCharacters(in: .whitespaces).hasPrefix("#")
        }
        guard let header = content.first else {
            throw BackupError.invalidDocument("The CSV has no header.")
        }
        let headers = header.map { field -> String in
            var name = field.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.hasPrefix("\u{feff}") { name.removeFirst() }
            return name
        }
        let rows = content.dropFirst().map { record -> [String: String] in
            var dict: [String: String] = [:]
            for (index, name) in headers.enumerated() where index < record.count {
                dict[name] = record[index]
            }
            return dict
        }
        return Parsed(headers: headers, rows: rows)
    }

    static func split(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false
        let chars = Array(text)
        var index = 0
        func finishRow() {
            row.append(field)
            field = ""
            if row.contains(where: { !$0.isEmpty }) {
                rows.append(row)
            }
            row = []
        }
        while index < chars.count {
            let character = chars[index]
            if inQuotes {
                if character == "\"" {
                    if index + 1 < chars.count, chars[index + 1] == "\"" {
                        field.append("\"")
                        index += 2
                        continue
                    }
                    inQuotes = false
                    index += 1
                    continue
                }
                field.append(character)
                index += 1
                continue
            }
            if character == "\"" {
                inQuotes = true
                index += 1
                continue
            }
            if character == "," {
                row.append(field)
                field = ""
                index += 1
                continue
            }
            if character == "\n" || character == "\r" || character == "\r\n" {
                if character == "\r", index + 1 < chars.count, chars[index + 1] == "\n" {
                    index += 1
                }
                finishRow()
                index += 1
                continue
            }
            field.append(character)
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            finishRow()
        }
        return rows
    }
}
