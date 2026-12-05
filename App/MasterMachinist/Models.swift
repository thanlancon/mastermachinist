import Foundation
import SwiftData
import MachinistCore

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
    var diameterInches: Double
    var fluteCount: Int
    var coating: String
    var depthOfCutInches: Double
    var widthOfCutInches: Double
    var pointAngleDegrees: Double
    var peckInches: Double
    var threadDesignation: String
    var threadsPerInch: Double
    var pitchInches: Double
    var majorDiameterInches: Double
    var includesCut: Bool
    var includesForm: Bool
    var hasCutDrill: Bool
    var cutDrillInches: Double
    var cutDrillName: String
    var hasFormDrill: Bool
    var formDrillInches: Double
    var formDrillName: String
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
        self.threadDesignation = ""
        self.threadsPerInch = 0
        self.pitchInches = 0
        self.majorDiameterInches = 0
        self.includesCut = kind == .tap
        self.includesForm = false
        self.hasCutDrill = false
        self.cutDrillInches = 0
        self.cutDrillName = ""
        self.hasFormDrill = false
        self.formDrillInches = 0
        self.formDrillName = ""
        self.createdAt = Date()
        self.updatedAt = Date()
        self.materials = []
    }

    var kind: ToolKind {
        get { ToolKind(rawValue: kindRaw) ?? .endMill }
        set { kindRaw = newValue.rawValue }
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
            threadDesignation: threadDesignation,
            threadsPerInch: threadsPerInch,
            pitchInches: pitchInches,
            majorDiameterInches: majorDiameterInches,
            includesCut: includesCut,
            includesForm: includesForm,
            cutDrillInches: hasCutDrill ? cutDrillInches : nil,
            cutDrillName: cutDrillName,
            formDrillInches: hasFormDrill ? formDrillInches : nil,
            formDrillName: formDrillName,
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
        threadDesignation = snapshot.threadDesignation
        threadsPerInch = snapshot.threadsPerInch
        pitchInches = snapshot.pitchInches
        majorDiameterInches = snapshot.majorDiameterInches
        includesCut = snapshot.includesCut
        includesForm = snapshot.includesForm
        hasCutDrill = snapshot.cutDrillInches != nil
        cutDrillInches = snapshot.cutDrillInches ?? 0
        cutDrillName = snapshot.cutDrillName
        hasFormDrill = snapshot.formDrillInches != nil
        formDrillInches = snapshot.formDrillInches ?? 0
        formDrillName = snapshot.formDrillName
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
    /// Schema V2: a tap's drill for this material only. hasDrill false uses the tool's drill.
    var hasDrill: Bool = false
    var drillInches: Double = 0
    var drillName: String = ""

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
            drillInches: hasDrill ? drillInches : nil,
            drillName: hasDrill ? drillName : nil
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
        hasDrill = snapshot.drillInches != nil
        drillInches = snapshot.drillInches ?? 0
        drillName = snapshot.drillName ?? ""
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
final class SDChartEdit {
    var rowID: String
    var isHidden: Bool
    var hasTargetOverride: Bool
    var targetPercent: Double
    var hasDrillOverride: Bool
    var drillInches: Double
    var note: String
    var isCustom: Bool
    var seriesRaw: String
    var styleRaw: String
    var designation: String
    var majorInches: Double
    var pitchInches: Double
    var familyRaw: String

    init(rowID: String, isCustom: Bool = false) {
        self.rowID = rowID
        self.isHidden = false
        self.hasTargetOverride = false
        self.targetPercent = 0
        self.hasDrillOverride = false
        self.drillInches = 0
        self.note = ""
        self.isCustom = isCustom
        self.seriesRaw = ThreadSeries.custom.rawValue
        self.styleRaw = TapStyle.cut.rawValue
        self.designation = ""
        self.majorInches = 0
        self.pitchInches = 0
        self.familyRaw = DrillFamily.inch.rawValue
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
