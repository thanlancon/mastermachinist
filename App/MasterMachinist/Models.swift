import Foundation
import SwiftData
import MachinistCore

/// A tool in the Library. Schema V5 (1.19). Every value is the tool's own copy; nothing links to a chart.
/// DOC, WOC, and peck live on each material. A tap saves a thread percent, and its drills are worked out from it.
@Model
final class SDTool {
    var id: UUID
    var kindRaw: String
    var name: String
    var toolNumber: String
    var maker: String
    var notes: String
    var isFavorite: Bool
    var unitOverrideRaw: String
    // End mill and drill
    var diameterInches: Double
    var fluteCount: Int
    var coating: String
    var pointAngleDegrees: Double
    // Tap
    var tapTypeRaw: String = "straight"
    var threadSize: String = ""
    var threadSeriesRaw: String = ""
    var majorDiameterInches: Double
    var pitchInches: Double
    var threadPercent: Double = 75
    /// HSS or carbide (V5). Picks which speeds the Materials list fills in.
    var toolMaterialRaw: String = "carbide"
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \SDMaterial.tool)
    var materials: [SDMaterial]

    init(id: UUID = UUID(), kind: ToolKind = .endMill, name: String = "") {
        self.id = id
        self.kindRaw = kind.rawValue
        self.name = name
        self.toolNumber = ""
        self.maker = ""
        self.notes = ""
        self.isFavorite = false
        self.unitOverrideRaw = ""
        self.diameterInches = 0
        self.fluteCount = kind == .endMill ? 4 : 0
        self.coating = ""
        self.pointAngleDegrees = 118
        self.tapTypeRaw = TapType.straight.rawValue
        self.threadSize = ""
        self.threadSeriesRaw = ""
        self.majorDiameterInches = 0
        self.pitchInches = 0
        self.threadPercent = TapChart.cutTargetPercent
        self.toolMaterialRaw = CutToolMaterial.carbide.rawValue
        self.createdAt = Date()
        self.updatedAt = Date()
        self.materials = []
    }

    var kind: ToolKind {
        get { ToolKind(rawValue: kindRaw) ?? .endMill }
        set { kindRaw = newValue.rawValue }
    }

    var tapType: TapType {
        get { TapType(rawValue: tapTypeRaw) ?? .straight }
        set { tapTypeRaw = newValue.rawValue }
    }

    var toolMaterial: CutToolMaterial {
        get { CutToolMaterial(rawValue: toolMaterialRaw) ?? .carbide }
        set { toolMaterialRaw = newValue.rawValue }
    }

    /// The nearest inch and millimetre tap drills for the thread percent.
    var tapDrills: TapDrillPair? {
        guard kind == .tap else { return nil }
        return TapChart.tapDrills(majorInches: majorDiameterInches, pitchInches: pitchInches, percent: threadPercent)
    }

    var threadSeries: ThreadSeries? {
        get { ThreadSeries(rawValue: threadSeriesRaw) }
        set { threadSeriesRaw = newValue?.rawValue ?? "" }
    }

    var cuttingDiameterInches: Double {
        kind == .tap ? majorDiameterInches : diameterInches
    }

    var unitOverride: UnitSystem? {
        get { unitOverrideRaw.isEmpty ? nil : UnitSystem(rawValue: unitOverrideRaw) }
        set { unitOverrideRaw = newValue?.rawValue ?? "" }
    }

    func snapshot() -> ToolSnapshot {
        let rows = materials.sorted { lhs, rhs in
            if lhs.sortIndex != rhs.sortIndex { return lhs.sortIndex < rhs.sortIndex }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return ToolSnapshot(
            id: id,
            kind: kind,
            name: name,
            toolNumber: toolNumber,
            maker: maker,
            notes: notes,
            isFavorite: isFavorite,
            unitOverride: unitOverride,
            diameterInches: diameterInches,
            fluteCount: fluteCount,
            coating: coating,
            toolMaterial: toolMaterial,
            pointAngleDegrees: pointAngleDegrees,
            tapType: tapType,
            threadSize: threadSize,
            threadSeries: threadSeries,
            majorDiameterInches: majorDiameterInches,
            pitchInches: pitchInches,
            threadPercent: threadPercent,
            createdAt: Timestamp.string(createdAt),
            updatedAt: Timestamp.string(updatedAt),
            materials: rows.map { $0.snapshot() }
        )
    }

    func apply(_ snapshot: ToolSnapshot) {
        id = snapshot.id
        kind = snapshot.kind
        name = snapshot.name
        toolNumber = snapshot.toolNumber
        maker = snapshot.maker
        notes = snapshot.notes
        isFavorite = snapshot.isFavorite
        unitOverride = snapshot.unitOverride
        diameterInches = snapshot.diameterInches
        fluteCount = snapshot.fluteCount
        coating = snapshot.coating
        toolMaterial = snapshot.toolMaterial
        pointAngleDegrees = snapshot.pointAngleDegrees
        tapType = snapshot.tapType
        threadSize = snapshot.threadSize
        threadSeries = snapshot.threadSeries
        majorDiameterInches = snapshot.majorDiameterInches
        pitchInches = snapshot.pitchInches
        threadPercent = snapshot.threadPercent
        createdAt = Timestamp.date(snapshot.createdAt)
        updatedAt = Timestamp.date(snapshot.updatedAt)
    }
}

@Model
final class SDMaterial {
    var id: UUID
    var name: String
    var groupName: String
    var surfaceFeetPerMinute: Double
    var chipInches: Double
    var notes: String
    var sortIndex: Int
    var tool: SDTool?
    /// End mill and drill: depth of cut in this material.
    var depthOfCutInches: Double = 0
    /// End mill: width of cut in this material.
    var widthOfCutInches: Double = 0
    /// Drill: peck depth in this material.
    var peckInches: Double = 0
    /// Tap only: a thread percent for this material. Nil uses the tap's thread percent.
    var threadPercent: Double? = nil
    /// The Materials list entry its default speeds come from (V5). Empty when none.
    var sourceMaterialID: String = ""

    init(
        id: UUID = UUID(),
        name: String = "",
        groupName: String = "",
        surfaceFeetPerMinute: Double = 0,
        chipInches: Double = 0,
        notes: String = "",
        sortIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.groupName = groupName
        self.surfaceFeetPerMinute = surfaceFeetPerMinute
        self.chipInches = chipInches
        self.notes = notes
        self.sortIndex = sortIndex
    }

    func snapshot() -> MaterialSnapshot {
        MaterialSnapshot(
            id: id,
            name: name,
            group: groupName,
            surfaceFeetPerMinute: surfaceFeetPerMinute,
            chipInches: chipInches,
            notes: notes,
            sortIndex: sortIndex,
            depthOfCutInches: depthOfCutInches,
            widthOfCutInches: widthOfCutInches,
            peckInches: peckInches,
            threadPercent: threadPercent,
            sourceID: sourceMaterialID
        )
    }

    func apply(_ snapshot: MaterialSnapshot) {
        id = snapshot.id
        name = snapshot.name
        groupName = snapshot.group
        surfaceFeetPerMinute = snapshot.surfaceFeetPerMinute
        chipInches = snapshot.chipInches
        notes = snapshot.notes
        sortIndex = snapshot.sortIndex
        depthOfCutInches = snapshot.depthOfCutInches
        widthOfCutInches = snapshot.widthOfCutInches
        peckInches = snapshot.peckInches
        threadPercent = snapshot.threadPercent
        sourceMaterialID = snapshot.sourceID
    }
}

@Model
final class SDCustomMaterial {
    var id: UUID
    var groupName: String
    var name: String

    init(id: UUID = UUID(), groupName: String = "Custom", name: String = "") {
        self.id = id
        self.groupName = groupName
        self.name = name
    }
}

@Model
final class SDPreference {
    var defaultUnitRaw: String
    var dismissedBackupHint: Bool

    init() {
        self.defaultUnitRaw = UnitSystem.inch.rawValue
        self.dismissedBackupHint = false
    }

    var defaultUnit: UnitSystem {
        get { UnitSystem(rawValue: defaultUnitRaw) ?? .inch }
        set { defaultUnitRaw = newValue.rawValue }
    }
}

enum Timestamp {
    static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func string(_ date: Date) -> String {
        formatter.string(from: date)
    }

    static func date(_ string: String) -> Date {
        formatter.date(from: string) ?? Date()
    }

    static func now() -> String {
        string(Date())
    }
}
