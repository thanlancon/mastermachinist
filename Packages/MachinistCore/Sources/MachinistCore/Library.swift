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
    /// End mill and drill: depth of cut in this material.
    public var depthOfCutInches: Double
    /// End mill: width of cut in this material.
    public var widthOfCutInches: Double
    /// Drill: peck depth in this material.
    public var peckInches: Double
    /// Tap only: a thread percent for this material. Nil uses the tap's thread percent.
    public var threadPercent: Double?
    /// The Materials list entry its default speeds come from. Empty when none.
    public var sourceID: String
    /// The operation these speeds are for, as a ToolOperation raw value (1.34). Empty when none.
    public var operation: String
    /// The Machines list id of the machine these speeds are for (1.34). Empty for any machine.
    public var machineID: String
    /// The machine's name, written to files so another phone can find its own copy of the machine. Blank inside the app.
    public var machineName: String = ""
    /// A tap drill read from a backup made before 1.7. The tool turns it into a thread percent. Never written.
    var legacyTapDrillInches: Double?

    public init(
        id: UUID,
        name: String,
        group: String = "",
        surfaceFeetPerMinute: Double = 0,
        chipInches: Double = 0,
        notes: String = "",
        sortIndex: Int = 0,
        depthOfCutInches: Double = 0,
        widthOfCutInches: Double = 0,
        peckInches: Double = 0,
        threadPercent: Double? = nil,
        sourceID: String = "",
        operation: String = "",
        machineID: String = ""
    ) {
        self.id = id
        self.name = name
        self.group = group
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chipInches = chipInches
        self.notes = notes
        self.sortIndex = sortIndex
        self.depthOfCutInches = depthOfCutInches
        self.widthOfCutInches = widthOfCutInches
        self.peckInches = peckInches
        self.threadPercent = threadPercent
        self.sourceID = sourceID
        self.operation = operation
        self.machineID = machineID
        self.legacyTapDrillInches = nil
    }

    enum CodingKeys: String, CodingKey {
        case id, name, group, surfaceFeetPerMinute, chipInches, notes, sortIndex
        case depthOfCutInches, widthOfCutInches, peckInches, threadPercent, sourceID, operation, machineID
        case machineName = "machine"
    }

    /// Names used by backups from 1.0 to 1.6.
    private enum LegacyKeys: String, CodingKey {
        case drillInches, tapDrillInches
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        group = try values.decodeIfPresent(String.self, forKey: .group) ?? ""
        surfaceFeetPerMinute = try values.decodeIfPresent(Double.self, forKey: .surfaceFeetPerMinute) ?? 0
        chipInches = try values.decodeIfPresent(Double.self, forKey: .chipInches) ?? 0
        notes = try values.decodeIfPresent(String.self, forKey: .notes) ?? ""
        sortIndex = try values.decodeIfPresent(Int.self, forKey: .sortIndex) ?? 0
        depthOfCutInches = try values.decodeIfPresent(Double.self, forKey: .depthOfCutInches) ?? 0
        widthOfCutInches = try values.decodeIfPresent(Double.self, forKey: .widthOfCutInches) ?? 0
        peckInches = try values.decodeIfPresent(Double.self, forKey: .peckInches) ?? 0
        threadPercent = try values.decodeIfPresent(Double.self, forKey: .threadPercent)
        sourceID = try values.decodeIfPresent(String.self, forKey: .sourceID) ?? ""
        operation = try values.decodeIfPresent(String.self, forKey: .operation) ?? ""
        machineID = try values.decodeIfPresent(String.self, forKey: .machineID) ?? ""
        machineName = try values.decodeIfPresent(String.self, forKey: .machineName) ?? ""
        if threadPercent == nil {
            let current = try legacy.decodeIfPresent(Double.self, forKey: .tapDrillInches)
            let older = try legacy.decodeIfPresent(Double.self, forKey: .drillInches)
            legacyTapDrillInches = current ?? older
        } else {
            legacyTapDrillInches = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        // Only what was entered: blank text and zero values are left out (they read back as blank and zero).
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        if !group.isEmpty { try values.encode(group, forKey: .group) }
        if surfaceFeetPerMinute != 0 { try values.encode(surfaceFeetPerMinute, forKey: .surfaceFeetPerMinute) }
        if chipInches != 0 { try values.encode(chipInches, forKey: .chipInches) }
        if !notes.isEmpty { try values.encode(notes, forKey: .notes) }
        if sortIndex != 0 { try values.encode(sortIndex, forKey: .sortIndex) }
        if depthOfCutInches != 0 { try values.encode(depthOfCutInches, forKey: .depthOfCutInches) }
        if widthOfCutInches != 0 { try values.encode(widthOfCutInches, forKey: .widthOfCutInches) }
        if peckInches != 0 { try values.encode(peckInches, forKey: .peckInches) }
        try values.encodeIfPresent(threadPercent, forKey: .threadPercent)
        if !sourceID.isEmpty { try values.encode(sourceID, forKey: .sourceID) }
        if !operation.isEmpty { try values.encode(operation, forKey: .operation) }
        if !machineID.isEmpty { try values.encode(machineID, forKey: .machineID) }
        if !machineName.isEmpty { try values.encode(machineName, forKey: .machineName) }
    }
}

/// A tool in the Library. Every value is the tool's own copy: nothing links back to a chart.
/// Depth of cut, width of cut, and peck live on each material, not on the tool.
public struct ToolSnapshot: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// One of the NX tool types (1.32). Saved under "kind"; older files hold only endMill, drill, or tap.
    public var type: ToolType {
        didSet {
            if type == .threadMill { tapType = .threadMill } else if type == .tap, tapType == .threadMill { tapType = .straight }
        }
    }
    /// How speeds and feeds are worked out for this tool. Setting a kind keeps the type when it already fits.
    public var kind: ToolKind {
        get { type.kind }
        set { if type.kind != newValue { type = ToolType.base(newValue) } }
    }
    /// Sizes beyond diameter, flutes, and angle, such as corner radius or insert shape.
    public var specs: ToolSpecs
    public var name: String
    public var toolNumber: String
    public var maker: String
    public var notes: String
    public var isFavorite: Bool
    public var unitOverride: UnitSystem?
    public var diameterInches: Double
    public var fluteCount: Int
    public var coating: String
    /// HSS or carbide. Picks which speeds the Materials list fills in.
    public var toolMaterial: CutToolMaterial
    public var pointAngleDegrees: Double
    /// Tap only: straight tap or thread milling tap.
    public var tapType: TapType
    /// Tap only: the size without the type, such as "1/4-20" or "M8 × 1.25".
    public var threadSize: String
    /// Tap only: UNC, UNF, metric coarse, or metric fine. Nil is any other thread.
    public var threadSeries: ThreadSeries?
    public var majorDiameterInches: Double
    public var pitchInches: Double
    /// Tap only: the thread percent. The tap drills are worked out from it.
    public var threadPercent: Double
    public var createdAt: String
    public var updatedAt: String
    public var materials: [MaterialSnapshot]

    public init(
        id: UUID,
        kind: ToolKind = .endMill,
        type: ToolType? = nil,
        name: String,
        toolNumber: String = "",
        maker: String = "",
        notes: String = "",
        isFavorite: Bool = false,
        unitOverride: UnitSystem? = nil,
        diameterInches: Double = 0,
        fluteCount: Int = 0,
        coating: String = "",
        toolMaterial: CutToolMaterial = .carbide,
        pointAngleDegrees: Double = 118,
        tapType: TapType = .straight,
        threadSize: String = "",
        threadSeries: ThreadSeries? = nil,
        majorDiameterInches: Double = 0,
        pitchInches: Double = 0,
        threadPercent: Double = TapChart.cutTargetPercent,
        specs: ToolSpecs = ToolSpecs(),
        createdAt: String = "",
        updatedAt: String = "",
        materials: [MaterialSnapshot] = []
    ) {
        self.id = id
        self.type = type ?? ToolType.base(kind)
        self.specs = specs
        self.name = name
        self.toolNumber = toolNumber
        self.maker = maker
        self.notes = notes
        self.isFavorite = isFavorite
        self.unitOverride = unitOverride
        self.diameterInches = diameterInches
        self.fluteCount = fluteCount
        self.coating = coating
        self.toolMaterial = toolMaterial
        self.pointAngleDegrees = pointAngleDegrees
        self.tapType = tapType
        self.threadSize = threadSize
        self.threadSeries = threadSeries
        self.majorDiameterInches = majorDiameterInches
        self.pitchInches = pitchInches
        self.threadPercent = threadPercent
        if self.type == .threadMill { self.tapType = .threadMill }
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.materials = materials
    }

    /// The diameter RPM is worked out from: the tap's major, a thread mill's cutter (else its major),
    /// nothing for lathe tools (the part sets the RPM), and the tool diameter for the rest.
    public var cuttingDiameterInches: Double {
        switch type {
        case .tap: return majorDiameterInches
        case .threadMill: return diameterInches > 0 ? diameterInches : majorDiameterInches
        default: return kind == .turning ? 0 : diameterInches
        }
    }

    /// Worked out from the pitch. Not stored.
    public var threadsPerInch: Double {
        pitchInches > 0 ? 1 / pitchInches : 0
    }

    /// "1/4-20 UNC" or "M8 × 1.25".
    public var threadName: String {
        ThreadName.display(size: threadSize, series: threadSeries)
    }

    /// The nearest inch and millimetre tap drills for the tap's thread percent.
    public var tapDrills: TapDrillPair? {
        guard kind == .tap else { return nil }
        return TapChart.tapDrills(majorInches: majorDiameterInches, pitchInches: pitchInches, percent: threadPercent)
    }

    /// The thread percent a material taps at: its own, or the tap's.
    public func threadPercent(for material: MaterialSnapshot) -> Double {
        material.threadPercent ?? threadPercent
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, name, toolNumber, maker, notes, isFavorite, unitOverride
        case diameterInches, fluteCount, coating, toolMaterial, pointAngleDegrees
        case tapType, threadSize, threadSeries, majorDiameterInches, pitchInches, threadPercent
        case specs
        case createdAt, updatedAt, materials
    }

    /// Names used by older backups. 1.0 to 1.4: thread designation, TPI, cut drill.
    /// 1.0 to 1.6: tool-level DOC, WOC, and peck, and a saved tap drill. Form tap fields are ignored.
    private enum LegacyKeys: String, CodingKey {
        case threadDesignation, threadsPerInch, cutDrillInches
        case tapDrillInches, depthOfCutInches, widthOfCutInches, peckInches
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        type = try values.decode(ToolType.self, forKey: .kind)
        if let text = try? values.decodeIfPresent(String.self, forKey: .specs) {
            specs = ToolSpecs(csv: text)
        } else {
            specs = try values.decodeIfPresent(ToolSpecs.self, forKey: .specs) ?? ToolSpecs()
        }
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        toolNumber = try values.decodeIfPresent(String.self, forKey: .toolNumber) ?? ""
        maker = try values.decodeIfPresent(String.self, forKey: .maker) ?? ""
        notes = try values.decodeIfPresent(String.self, forKey: .notes) ?? ""
        isFavorite = try values.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        unitOverride = try values.decodeIfPresent(UnitSystem.self, forKey: .unitOverride)
        diameterInches = try values.decodeIfPresent(Double.self, forKey: .diameterInches) ?? 0
        fluteCount = try values.decodeIfPresent(Int.self, forKey: .fluteCount) ?? 0
        coating = try values.decodeIfPresent(String.self, forKey: .coating) ?? ""
        toolMaterial = try values.decodeIfPresent(CutToolMaterial.self, forKey: .toolMaterial) ?? .carbide
        pointAngleDegrees = try values.decodeIfPresent(Double.self, forKey: .pointAngleDegrees) ?? 118
        tapType = try values.decodeIfPresent(TapType.self, forKey: .tapType) ?? .straight
        if type == .tap, tapType == .threadMill { type = .threadMill }
        if type == .threadMill { tapType = .threadMill }
        if let size = try values.decodeIfPresent(String.self, forKey: .threadSize) {
            threadSize = size
            threadSeries = try values.decodeIfPresent(ThreadSeries.self, forKey: .threadSeries)
        } else {
            let designation = try legacy.decodeIfPresent(String.self, forKey: .threadDesignation) ?? ""
            let split = ThreadName.split(designation)
            threadSize = split.size
            threadSeries = split.series
        }
        majorDiameterInches = try values.decodeIfPresent(Double.self, forKey: .majorDiameterInches) ?? 0
        if let pitch = try values.decodeIfPresent(Double.self, forKey: .pitchInches) {
            pitchInches = pitch
        } else {
            let tpi = try legacy.decodeIfPresent(Double.self, forKey: .threadsPerInch) ?? 0
            pitchInches = tpi > 0 ? 1 / tpi : 0
        }
        if let percent = try values.decodeIfPresent(Double.self, forKey: .threadPercent) {
            threadPercent = percent
        } else {
            let current = try legacy.decodeIfPresent(Double.self, forKey: .tapDrillInches)
            let older = try legacy.decodeIfPresent(Double.self, forKey: .cutDrillInches)
            let drill = current ?? older
            threadPercent = TapChart.percent(forDrill: drill, majorInches: majorDiameterInches, pitchInches: pitchInches)
                ?? TapChart.cutTargetPercent
        }
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        updatedAt = try values.decodeIfPresent(String.self, forKey: .updatedAt) ?? ""
        materials = try values.decodeIfPresent([MaterialSnapshot].self, forKey: .materials) ?? []
        let legacyDepth = try legacy.decodeIfPresent(Double.self, forKey: .depthOfCutInches) ?? 0
        let legacyWidth = try legacy.decodeIfPresent(Double.self, forKey: .widthOfCutInches) ?? 0
        let legacyPeck = try legacy.decodeIfPresent(Double.self, forKey: .peckInches) ?? 0
        carryLegacy(depth: legacyDepth, width: legacyWidth, peck: legacyPeck)
    }

    /// Writes only what was entered. A value left blank, at zero, or at its starting value
    /// (carbide, 118° point, straight tap, 75% thread) is left out and reads back the same.
    /// Point angle is always written for a drill, and thread percent for a tap.
    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(type, forKey: .kind)
        try values.encode(name, forKey: .name)
        if !toolNumber.isEmpty { try values.encode(toolNumber, forKey: .toolNumber) }
        if !maker.isEmpty { try values.encode(maker, forKey: .maker) }
        if !notes.isEmpty { try values.encode(notes, forKey: .notes) }
        if isFavorite { try values.encode(true, forKey: .isFavorite) }
        try values.encodeIfPresent(unitOverride, forKey: .unitOverride)
        if diameterInches != 0 { try values.encode(diameterInches, forKey: .diameterInches) }
        if fluteCount != 0 { try values.encode(fluteCount, forKey: .fluteCount) }
        if !coating.isEmpty { try values.encode(coating, forKey: .coating) }
        if toolMaterial != .carbide { try values.encode(toolMaterial, forKey: .toolMaterial) }
        if kind == .drill || pointAngleDegrees != 118 { try values.encode(pointAngleDegrees, forKey: .pointAngleDegrees) }
        if tapType != .straight { try values.encode(tapType, forKey: .tapType) }
        if !specs.isEmpty { try values.encode(specs, forKey: .specs) }
        if !threadSize.isEmpty || threadSeries != nil {
            try values.encode(threadSize, forKey: .threadSize)
            try values.encodeIfPresent(threadSeries, forKey: .threadSeries)
        }
        if majorDiameterInches != 0 { try values.encode(majorDiameterInches, forKey: .majorDiameterInches) }
        if pitchInches != 0 { try values.encode(pitchInches, forKey: .pitchInches) }
        if kind == .tap || threadPercent != TapChart.cutTargetPercent { try values.encode(threadPercent, forKey: .threadPercent) }
        if !createdAt.isEmpty { try values.encode(createdAt, forKey: .createdAt) }
        if !updatedAt.isEmpty { try values.encode(updatedAt, forKey: .updatedAt) }
        if !materials.isEmpty { try values.encode(materials, forKey: .materials) }
    }

    /// Moves values from a pre-1.7 backup onto the materials: the tool's DOC, WOC, and peck go to
    /// every material that has none of its own, and a material's saved tap drill becomes its thread percent.
    mutating func carryLegacy(depth: Double, width: Double, peck: Double) {
        for index in materials.indices {
            if kind != .tap {
                if materials[index].depthOfCutInches == 0 { materials[index].depthOfCutInches = depth }
                if kind == .endMill, materials[index].widthOfCutInches == 0 { materials[index].widthOfCutInches = width }
                if kind == .drill, materials[index].peckInches == 0 { materials[index].peckInches = peck }
            }
            if let drill = materials[index].legacyTapDrillInches {
                if kind == .tap, materials[index].threadPercent == nil {
                    materials[index].threadPercent = TapChart.percent(forDrill: drill, majorInches: majorDiameterInches, pitchInches: pitchInches)
                }
                materials[index].legacyTapDrillInches = nil
            }
        }
    }
}

public struct LibrarySnapshot: Codable, Equatable, Sendable {
    public static let formatID = "mastermachinist.library"
    /// 3 (1.7): thread percent instead of a saved tap drill, tap type, and DOC, WOC, and peck per material.
    /// 2 (1.5): tap drill and thread type, no form taps, no chart edits. Versions 1 and 2 still read.
    /// 4 (1.32): NX tool types and their sizes (specs).
    /// 5 (1.37): the Materials list, CNC code files, and NX shortcuts. A file can hold only some categories.
    public static let formatVersion = 5
    public static let readableVersions = 1...formatVersion

    public var format: String
    public var version: Int
    public var exportedAt: String?
    public var defaultUnit: UnitSystem
    public var customMaterials: [CustomMaterialSnapshot]
    public var tools: [ToolSnapshot]
    /// Machines library (1.20). Nil in older backups, which then leave the machines alone.
    public var machines: [MachineProfile]?
    /// Manufacturers list (1.20). Nil in older backups.
    public var manufacturers: [String]?
    /// Materials list (1.37). Nil in older backups.
    public var materialList: [CutMaterialEntry]?
    /// CNC code files (1.37). Nil in older backups.
    public var codes: [CodeFileSnapshot]?
    /// NX Shortcuts (1.37). Nil in older backups.
    public var nxShortcuts: [NXShortcut]?

    enum CodingKeys: String, CodingKey {
        case format, version, exportedAt, defaultUnit, customMaterials, tools, machines, manufacturers
        case materialList = "materials"
        case codes, nxShortcuts
    }

    public init(
        format: String = LibrarySnapshot.formatID,
        version: Int = LibrarySnapshot.formatVersion,
        exportedAt: String? = nil,
        defaultUnit: UnitSystem = .inch,
        customMaterials: [CustomMaterialSnapshot] = [],
        tools: [ToolSnapshot] = [],
        machines: [MachineProfile]? = nil,
        manufacturers: [String]? = nil,
        materialList: [CutMaterialEntry]? = nil,
        codes: [CodeFileSnapshot]? = nil,
        nxShortcuts: [NXShortcut]? = nil
    ) {
        self.format = format
        self.version = version
        self.exportedAt = exportedAt
        self.defaultUnit = defaultUnit
        self.customMaterials = customMaterials
        self.tools = tools
        self.machines = machines
        self.manufacturers = manufacturers
        self.materialList = materialList
        self.codes = codes
        self.nxShortcuts = nxShortcuts
    }

    /// Only the format is required, so a file with one category, or one made by hand, still reads.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? Self.formatID
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? Self.formatVersion
        exportedAt = try c.decodeIfPresent(String.self, forKey: .exportedAt)
        defaultUnit = try c.decodeIfPresent(UnitSystem.self, forKey: .defaultUnit) ?? .inch
        customMaterials = try c.decodeIfPresent([CustomMaterialSnapshot].self, forKey: .customMaterials) ?? []
        tools = try c.decodeIfPresent([ToolSnapshot].self, forKey: .tools) ?? []
        machines = try c.decodeIfPresent([MachineProfile].self, forKey: .machines)
        manufacturers = try c.decodeIfPresent([String].self, forKey: .manufacturers)
        materialList = try c.decodeIfPresent([CutMaterialEntry].self, forKey: .materialList)
        codes = try c.decodeIfPresent([CodeFileSnapshot].self, forKey: .codes)
        nxShortcuts = try c.decodeIfPresent([NXShortcut].self, forKey: .nxShortcuts)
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
            if let machines = incoming.machines {
                merged.machines = mergeMachines(existing.machines ?? [], machines)
            }
            if let names = incoming.manufacturers {
                merged.manufacturers = ManufacturerList.normalized((existing.manufacturers ?? []) + names)
            }
            return merged
        }
    }

    /// Adds machines not already here (same id, or same name ignoring case).
    static func mergeMachines(_ existing: [MachineProfile], _ incoming: [MachineProfile]) -> [MachineProfile] {
        var result = existing
        for machine in incoming {
            if result.contains(where: { $0.id == machine.id }) { continue }
            let key = machine.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !key.isEmpty, result.contains(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }) { continue }
            result.append(machine)
        }
        return result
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
}

/// Library sort orders.
public enum LibrarySort: String, CaseIterable, Sendable, Identifiable {
    case name
    case size
    case newest
    case recentlyEdited

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .name: return "Name"
        case .size: return "Size"
        case .newest: return "Newest"
        case .recentlyEdited: return "Recently edited"
        }
    }
}

public enum LibraryText {
    /// The second line of a Library row: size or thread, tap drill, and material count.
    public static func subtitle(for tool: ToolSnapshot, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        let count = tool.materials.count
        var parts: [String] = []
        func size(_ inches: Double) -> String {
            ShopFormat.length(inches, unit: unit, locale: locale) + " " + unit.lengthUnit
        }
        switch tool.type {
        case .threadMill:
            let thread = tool.threadName
            if !thread.isEmpty, thread != tool.name { parts.append(thread) }
            if tool.diameterInches > 0 { parts.append("Ø " + size(tool.diameterInches)) }
            if tool.fluteCount > 0 { parts.append(tool.fluteCount == 1 ? "1 flute" : "\(tool.fluteCount) flutes") }
        default:
            if tool.kind != .tap {
                parts.append(contentsOf: specParts(tool, unit: unit, locale: locale, limit: 4))
                break
            }
            parts.append(tool.tapType.title)
            let thread = tool.threadName
            if !thread.isEmpty, thread != tool.name { parts.append(thread) }
            if let drills = tool.tapDrills {
                parts.append("Drill \(drills.inch.drill.name) or \(drills.metric.drill.name)")
            } else {
                parts.append("No tap drill")
            }
        }
        parts.append(count == 1 ? "1 material" : "\(count) materials")
        return parts.joined(separator: " · ")
    }

    /// Up to `limit` entered sizes, such as "0.5000 in", "4 flutes", "Corner R 0.0300 in", or "C 80°".
    public static func specParts(_ tool: ToolSnapshot, unit: UnitSystem, locale: Locale = Locale(identifier: "en_US_POSIX"), limit: Int = 4) -> [String] {
        var parts: [String] = []
        for field in tool.type.fields {
            if parts.count >= limit { break }
            if field.key == .holder { continue }
            let value = tool.display(field, unit: unit, locale: locale)
            guard !value.isEmpty else { continue }
            switch field.format {
            case .count:
                let count = Int(tool.number(field.key))
                let word = field.title.lowercased()
                parts.append(count == 1 ? "1 \(word.hasSuffix("s") ? String(word.dropLast()) : word)" : "\(count) \(word)")
            case .length:
                let sized = value + " " + unit.lengthUnit
                parts.append(field.key == .diameter ? (field.title == ToolFieldKey.diameter.title ? sized : "\(field.title) \(sized)") : "\(field.title) \(sized)")
            case .angle:
                parts.append(value)
            case .text, .choice:
                parts.append(field.key == .hand ? "\(value) hand" : value)
            }
        }
        return parts
    }

    /// True when `lhs` comes before `rhs` in the given order. Ties fall back to the name.
    public static func inOrder(_ lhs: ToolSnapshot, _ rhs: ToolSnapshot, by sort: LibrarySort) -> Bool {
        func byName() -> Bool {
            let result = lhs.name.localizedStandardCompare(rhs.name)
            if result != .orderedSame { return result == .orderedAscending }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        switch sort {
        case .name:
            return byName()
        case .size:
            if abs(lhs.cuttingDiameterInches - rhs.cuttingDiameterInches) > 1e-9 {
                return lhs.cuttingDiameterInches < rhs.cuttingDiameterInches
            }
            if abs(lhs.pitchInches - rhs.pitchInches) > 1e-9 {
                return lhs.pitchInches > rhs.pitchInches
            }
            return byName()
        case .newest:
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return byName()
        case .recentlyEdited:
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            return byName()
        }
    }

    public static func sorted(_ tools: [ToolSnapshot], by sort: LibrarySort) -> [ToolSnapshot] {
        tools.sorted { inOrder($0, $1, by: sort) }
    }

    public static func matches(_ tool: ToolSnapshot, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        var parts = [
            tool.name, tool.toolNumber, tool.maker, tool.notes, tool.threadName,
            tool.coating, tool.type.title, tool.type.sectionTitle,
        ]
        if !tool.toolNumber.isEmpty { parts.append("T" + tool.toolNumber) }
        parts.append(contentsOf: tool.specs.texts.values)
        if tool.kind == .tap {
            parts.append(tool.tapType.title)
            if let drills = tool.tapDrills { parts.append(contentsOf: drills.both.map(\.drill.name)) }
        }
        for material in tool.materials {
            parts.append(material.name)
            parts.append(material.group)
            parts.append(material.notes)
            if let operation = tool.type.operation(saved: material.operation) { parts.append(operation.title) }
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
        case .turning:
            if tool.type.needsDiameter, tool.diameterInches <= 0 { issues.append("Enter a diameter greater than zero.") }
        case .tap:
            if tool.majorDiameterInches <= 0 || tool.pitchInches <= 0 {
                issues.append("Enter the major diameter and pitch.")
            }
            if tool.threadPercent <= 0 { issues.append("Enter a thread % greater than zero.") }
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
        if material.depthOfCutInches < 0 || material.widthOfCutInches < 0 || material.peckInches < 0 {
            issues.append("DOC, WOC, and peck can't be negative.")
        }
        if let percent = material.threadPercent, percent <= 0 {
            issues.append("Enter a thread % greater than zero.")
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
            return "This backup is version \(version), and this app reads up to version \(LibrarySnapshot.formatVersion). Update the app, then import it again."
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
        throw BackupError.unrecognizedFormat
    }

    /// Reads version 3, 2, and 1 backups. Version 1 chart edits and form tap fields are ignored.
    public static func decodeJSON(_ data: Data) throws -> LibrarySnapshot {
        struct Header: Decodable {
            var format: String?
            var version: Int?
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data) else {
            throw BackupError.invalidDocument("The JSON backup could not be read.")
        }
        guard header.format == LibrarySnapshot.formatID else { throw BackupError.unrecognizedFormat }
        let version = header.version ?? 0
        guard LibrarySnapshot.readableVersions.contains(version) else {
            throw BackupError.unsupportedVersion(version)
        }
        do {
            var snapshot = try decoder.decode(LibrarySnapshot.self, from: data)
            snapshot.version = LibrarySnapshot.formatVersion
            return snapshot
        } catch {
            throw BackupError.invalidDocument("The JSON backup could not be read.")
        }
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
}
