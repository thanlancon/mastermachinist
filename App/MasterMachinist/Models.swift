import Foundation
import SwiftData
import MachinistCore

/// A tool in the Library. Schema V3 (1.5). Every value is the tool's own copy; nothing links to a chart.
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
    var depthOfCutInches: Double
    var widthOfCutInches: Double
    var pointAngleDegrees: Double
    var peckInches: Double
    // Tap
    var threadSize: String = ""
    var threadSeriesRaw: String = ""
    var majorDiameterInches: Double
    var pitchInches: Double
    var tapDrillInches: Double? = nil
    var tapDrillName: String = ""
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
        self.depthOfCutInches = 0
        self.widthOfCutInches = 0
        self.pointAngleDegrees = 118
        self.peckInches = 0
        self.threadSize = ""
        self.threadSeriesRaw = ""
        self.majorDiameterInches = 0
        self.pitchInches = 0
        self.tapDrillInches = nil
        self.tapDrillName = ""
        self.createdAt = Date()
        self.updatedAt = Date()
        self.materials = []
    }

    var kind: ToolKind {
        get { ToolKind(rawValue: kindRaw) ?? .endMill }
        set { kindRaw = newValue.rawValue }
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
            depthOfCutInches: depthOfCutInches,
            widthOfCutInches: widthOfCutInches,
            pointAngleDegrees: pointAngleDegrees,
            peckInches: peckInches,
            threadSize: threadSize,
            threadSeries: threadSeries,
            majorDiameterInches: majorDiameterInches,
            pitchInches: pitchInches,
            tapDrillInches: tapDrillInches,
            tapDrillName: tapDrillName,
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
        depthOfCutInches = snapshot.depthOfCutInches
        widthOfCutInches = snapshot.widthOfCutInches
        pointAngleDegrees = snapshot.pointAngleDegrees
        peckInches = snapshot.peckInches
        threadSize = snapshot.threadSize
        threadSeries = snapshot.threadSeries
        majorDiameterInches = snapshot.majorDiameterInches
        pitchInches = snapshot.pitchInches
        tapDrillInches = snapshot.tapDrillInches
        tapDrillName = snapshot.tapDrillName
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
    /// Tap only: a tap drill for this material. Nil uses the tool's tap drill.
    var tapDrillInches: Double? = nil
    var tapDrillName: String = ""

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
            tapDrillInches: tapDrillInches,
            tapDrillName: tapDrillInches == nil ? "" : tapDrillName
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
        tapDrillInches = snapshot.tapDrillInches
        tapDrillName = snapshot.tapDrillInches == nil ? "" : snapshot.tapDrillName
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
