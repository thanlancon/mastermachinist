import Foundation
import SwiftData
import MachinistCore

/// A tool in the Library. Schema V7 (1.34): each material can name its operation and machine. Since V6 (1.32): kind text holds an NX tool type, and specs hold its sizes. Every value is the tool's own copy; nothing links to a chart.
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
    /// Sizes beyond diameter, flutes, and angle (V6), as JSON. Empty when none are entered.
    var specsRaw: String = ""
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \SDMaterial.tool)
    var materials: [SDMaterial]

    convenience init(id: UUID = UUID(), kind: ToolKind, name: String = "") {
        self.init(id: id, type: ToolType.base(kind), name: name)
    }

    init(id: UUID = UUID(), type: ToolType = .endMill, name: String = "") {
        self.id = id
        self.kindRaw = type.rawValue
        self.name = name
        self.toolNumber = ""
        self.maker = ""
        self.notes = ""
        self.isFavorite = false
        self.unitOverrideRaw = ""
        self.diameterInches = 0
        self.fluteCount = type.startingFlutes
        self.coating = ""
        self.pointAngleDegrees = type.startingAngle
        self.tapTypeRaw = type == .threadMill ? TapType.threadMill.rawValue : TapType.straight.rawValue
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

    /// The NX tool type. A tap saved as a thread milling tap (before 1.32) shows as a Thread mill.
    var toolType: ToolType {
        get {
            let type = ToolType(rawValue: kindRaw) ?? .endMill
            return type == .tap && tapTypeRaw == TapType.threadMill.rawValue ? .threadMill : type
        }
        set {
            kindRaw = newValue.rawValue
            if newValue == .threadMill {
                tapTypeRaw = TapType.threadMill.rawValue
            } else if newValue == .tap, tapTypeRaw == TapType.threadMill.rawValue {
                tapTypeRaw = TapType.straight.rawValue
            }
        }
    }

    /// How speeds and feeds are worked out. Setting a kind keeps the type when it already fits.
    var kind: ToolKind {
        get { toolType.kind }
        set { if toolType.kind != newValue { toolType = ToolType.base(newValue) } }
    }

    /// How the feed is worked out: a thread mill feeds like an end mill (RPM × flutes × FPT).
    var feedKind: ToolKind { toolType.feedKind }

    var specs: ToolSpecs {
        get { ToolSpecs(stored: specsRaw) }
        set { specsRaw = newValue.stored }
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
        switch toolType {
        case .tap: return majorDiameterInches
        case .threadMill: return diameterInches > 0 ? diameterInches : majorDiameterInches
        default: return kind == .turning ? 0 : diameterInches
        }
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
            type: toolType,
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
            specs: specs,
            createdAt: Timestamp.string(createdAt),
            updatedAt: Timestamp.string(updatedAt),
            materials: rows.map { $0.snapshot() }
        )
    }

    func apply(_ snapshot: ToolSnapshot) {
        id = snapshot.id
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
        toolType = snapshot.type == .tap && snapshot.tapType == .threadMill ? .threadMill : snapshot.type
        specs = snapshot.specs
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
    /// The operation its speeds are for (V7), a ToolOperation raw value. Empty when none.
    var operationRaw: String = ""
    /// The Machines list id of the machine its speeds are for (V7). Empty for any machine.
    var machineID: String = ""

    /// The operation, when the tool's type can do it.
    var operation: ToolOperation? { tool?.toolType.operation(saved: operationRaw) }

    /// "Aluminum 6061-T6 · Facing", or just the name.
    var title: String {
        let shown = name.isEmpty ? "Untitled" : name
        return operation.map { "\(shown) · \($0.title)" } ?? shown
    }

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
            sourceID: sourceMaterialID,
            operation: operationRaw,
            machineID: machineID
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
        operationRaw = snapshot.operation
        machineID = snapshot.machineID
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
