import Foundation
import SwiftData
import MachinistCore

// Saved-data versions.
//
// V1 is the model builds 1.0 to 1.2 shipped with. V2 (1.3 and 1.4) adds a per-material tap drill.
// Their classes below are frozen copies: never edit them, because installed stores are matched against them.
// V3 (1.5 and 1.6): one tap drill per tap (no form taps), thread size and type, an optional per-material
// tap drill, and no chart edits (the charts are read-only reference data).
// V4 (1.7 to 1.18): a tap saves a thread percent (its inch and metric drills are worked out from it) and a
// tap type; DOC, WOC, and peck move from the tool to each material.
// V5 (1.19 to 1.31): a tool saves its tool material (HSS or carbide), and a material saves the Materials list
// entry its default speeds come from.
// V6 (1.32) is the current model in Models.swift: a tool saves its sizes (specs JSON), and its kind text holds
// one of the NX tool types (endMill, drill, and tap keep their old text).
//
// To change a stored model later:
// 1. Copy the current classes from Models.swift into a new frozen `MasterMachinistSchemaV5` body.
// 2. Change Models.swift, add `MasterMachinistSchemaV6` pointing at it, and add a V5 -> V6 stage.
// 3. Point `MasterMachinistSchema.Current` at V6.

enum MasterMachinistSchemaV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDChartEdit.self, SDPreference.self]
    }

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

        init() {
            self.id = UUID()
            self.kindRaw = ""
            self.name = ""
            self.toolNumber = ""
            self.maker = ""
            self.notes = ""
            self.isFavorite = false
            self.unitOverrideRaw = ""
            self.diameterInches = 0
            self.fluteCount = 0
            self.coating = ""
            self.depthOfCutInches = 0
            self.widthOfCutInches = 0
            self.pointAngleDegrees = 0
            self.peckInches = 0
            self.threadDesignation = ""
            self.threadsPerInch = 0
            self.pitchInches = 0
            self.majorDiameterInches = 0
            self.includesCut = false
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

        init() {
            self.id = UUID()
            self.name = ""
            self.groupName = ""
            self.surfaceFeetPerMinute = 0
            self.chipInches = 0
            self.notes = ""
            self.sortIndex = 0
            self.tool = nil
        }
    }

    @Model
    final class SDCustomMaterial {
        var id: UUID
        var groupName: String
        var name: String

        init() {
            self.id = UUID()
            self.groupName = ""
            self.name = ""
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

        init() {
            self.rowID = ""
            self.isHidden = false
            self.hasTargetOverride = false
            self.targetPercent = 0
            self.hasDrillOverride = false
            self.drillInches = 0
            self.note = ""
            self.isCustom = false
            self.seriesRaw = ""
            self.styleRaw = ""
            self.designation = ""
            self.majorInches = 0
            self.pitchInches = 0
            self.familyRaw = ""
        }
    }

    @Model
    final class SDPreference {
        var defaultUnitRaw: String
        var dismissedBackupHint: Bool

        init() {
            self.defaultUnitRaw = ""
            self.dismissedBackupHint = false
        }
    }
}

enum MasterMachinistSchemaV2: VersionedSchema {
    static var versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDChartEdit.self, SDPreference.self]
    }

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

        init() {
            self.id = UUID()
            self.kindRaw = ""
            self.name = ""
            self.toolNumber = ""
            self.maker = ""
            self.notes = ""
            self.isFavorite = false
            self.unitOverrideRaw = ""
            self.diameterInches = 0
            self.fluteCount = 0
            self.coating = ""
            self.depthOfCutInches = 0
            self.widthOfCutInches = 0
            self.pointAngleDegrees = 0
            self.peckInches = 0
            self.threadDesignation = ""
            self.threadsPerInch = 0
            self.pitchInches = 0
            self.majorDiameterInches = 0
            self.includesCut = false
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
        var hasDrill: Bool = false
        var drillInches: Double = 0
        var drillName: String = ""

        init() {
            self.id = UUID()
            self.name = ""
            self.groupName = ""
            self.surfaceFeetPerMinute = 0
            self.chipInches = 0
            self.notes = ""
            self.sortIndex = 0
            self.tool = nil
        }
    }

    @Model
    final class SDCustomMaterial {
        var id: UUID
        var groupName: String
        var name: String

        init() {
            self.id = UUID()
            self.groupName = ""
            self.name = ""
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

        init() {
            self.rowID = ""
            self.isHidden = false
            self.hasTargetOverride = false
            self.targetPercent = 0
            self.hasDrillOverride = false
            self.drillInches = 0
            self.note = ""
            self.isCustom = false
            self.seriesRaw = ""
            self.styleRaw = ""
            self.designation = ""
            self.majorInches = 0
            self.pitchInches = 0
            self.familyRaw = ""
        }
    }

    @Model
    final class SDPreference {
        var defaultUnitRaw: String
        var dismissedBackupHint: Bool

        init() {
            self.defaultUnitRaw = ""
            self.dismissedBackupHint = false
        }
    }
}

enum MasterMachinistSchemaV3: VersionedSchema {
    static var versionIdentifier = Schema.Version(3, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDPreference.self]
    }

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

        init() {
            self.id = UUID()
            self.kindRaw = ""
            self.name = ""
            self.toolNumber = ""
            self.maker = ""
            self.notes = ""
            self.isFavorite = false
            self.unitOverrideRaw = ""
            self.diameterInches = 0
            self.fluteCount = 0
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
        var tapDrillInches: Double? = nil
        var tapDrillName: String = ""

        init() {
            self.id = UUID()
            self.name = ""
            self.groupName = ""
            self.surfaceFeetPerMinute = 0
            self.chipInches = 0
            self.notes = ""
            self.sortIndex = 0
        }
    }

    @Model
    final class SDCustomMaterial {
        var id: UUID
        var groupName: String
        var name: String

        init() {
            self.id = UUID()
            self.groupName = ""
            self.name = ""
        }
    }

    @Model
    final class SDPreference {
        var defaultUnitRaw: String
        var dismissedBackupHint: Bool

        init() {
            self.defaultUnitRaw = ""
            self.dismissedBackupHint = false
        }
    }
}

enum MasterMachinistSchemaV4: VersionedSchema {
    static var versionIdentifier = Schema.Version(4, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDPreference.self]
    }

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
        var pointAngleDegrees: Double
        var tapTypeRaw: String = "straight"
        var threadSize: String = ""
        var threadSeriesRaw: String = ""
        var majorDiameterInches: Double
        var pitchInches: Double
        var threadPercent: Double = 75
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
            self.createdAt = Date()
            self.updatedAt = Date()
            self.materials = []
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
        var depthOfCutInches: Double = 0
        var widthOfCutInches: Double = 0
        var peckInches: Double = 0
        var threadPercent: Double? = nil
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
    }
}

enum MasterMachinistSchemaV5: VersionedSchema {
    static var versionIdentifier = Schema.Version(5, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDPreference.self]
    }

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
        var pointAngleDegrees: Double
        var tapTypeRaw: String = "straight"
        var threadSize: String = ""
        var threadSeriesRaw: String = ""
        var majorDiameterInches: Double
        var pitchInches: Double
        var threadPercent: Double = 75
        var toolMaterialRaw: String = "carbide"
        var createdAt: Date
        var updatedAt: Date

        @Relationship(deleteRule: .cascade, inverse: \SDMaterial.tool)
        var materials: [SDMaterial]

        init(id: UUID = UUID()) {
            self.id = id
            self.kindRaw = "endMill"
            self.name = ""
            self.toolNumber = ""
            self.maker = ""
            self.notes = ""
            self.isFavorite = false
            self.unitOverrideRaw = ""
            self.diameterInches = 0
            self.fluteCount = 4
            self.coating = ""
            self.pointAngleDegrees = 118
            self.majorDiameterInches = 0
            self.pitchInches = 0
            self.createdAt = Date()
            self.updatedAt = Date()
            self.materials = []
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
        var depthOfCutInches: Double = 0
        var widthOfCutInches: Double = 0
        var peckInches: Double = 0
        var threadPercent: Double? = nil
        var sourceMaterialID: String = ""

        init(id: UUID = UUID()) {
            self.id = id
            self.name = ""
            self.groupName = ""
            self.surfaceFeetPerMinute = 0
            self.chipInches = 0
            self.notes = ""
            self.sortIndex = 0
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
    }
}

/// Frozen copy of 1.32 and 1.33.
enum MasterMachinistSchemaV6: VersionedSchema {
    static var versionIdentifier = Schema.Version(6, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDPreference.self]
    }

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
        var pointAngleDegrees: Double
        var tapTypeRaw: String = "straight"
        var threadSize: String = ""
        var threadSeriesRaw: String = ""
        var majorDiameterInches: Double
        var pitchInches: Double
        var threadPercent: Double = 75
        var toolMaterialRaw: String = "carbide"
        var specsRaw: String = ""
        var createdAt: Date
        var updatedAt: Date

        @Relationship(deleteRule: .cascade, inverse: \SDMaterial.tool)
        var materials: [SDMaterial]

        init(id: UUID = UUID()) {
            self.id = id
            self.kindRaw = "endMill"
            self.name = ""
            self.toolNumber = ""
            self.maker = ""
            self.notes = ""
            self.isFavorite = false
            self.unitOverrideRaw = ""
            self.diameterInches = 0
            self.fluteCount = 4
            self.coating = ""
            self.pointAngleDegrees = 118
            self.majorDiameterInches = 0
            self.pitchInches = 0
            self.createdAt = Date()
            self.updatedAt = Date()
            self.materials = []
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
        var depthOfCutInches: Double = 0
        var widthOfCutInches: Double = 0
        var peckInches: Double = 0
        var threadPercent: Double? = nil
        var sourceMaterialID: String = ""

        init(id: UUID = UUID()) {
            self.id = id
            self.name = ""
            self.groupName = ""
            self.surfaceFeetPerMinute = 0
            self.chipInches = 0
            self.notes = ""
            self.sortIndex = 0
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
    }
}

enum MasterMachinistSchemaV7: VersionedSchema {
    static var versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDPreference.self]
    }
}

enum MasterMachinistMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [MasterMachinistSchemaV1.self, MasterMachinistSchemaV2.self, MasterMachinistSchemaV3.self, MasterMachinistSchemaV4.self, MasterMachinistSchemaV5.self, MasterMachinistSchemaV6.self, MasterMachinistSchemaV7.self]
    }

    static var stages: [MigrationStage] {
        [v1ToV2, v2ToV3, v3ToV4, v4ToV5, v5ToV6, v6ToV7]
    }

    /// V7 only adds a material's operation and machine (empty by default).
    static let v6ToV7 = MigrationStage.lightweight(
        fromVersion: MasterMachinistSchemaV6.self,
        toVersion: MasterMachinistSchemaV7.self
    )

    /// V6 only adds a tool's sizes (specs, empty by default); the new tool types reuse the saved kind text.
    static let v5ToV6 = MigrationStage.lightweight(
        fromVersion: MasterMachinistSchemaV5.self,
        toVersion: MasterMachinistSchemaV6.self
    )

    /// V5 only adds the tool material (carbide by default) and a material's source, so a lightweight migration is enough.
    static let v4ToV5 = MigrationStage.lightweight(
        fromVersion: MasterMachinistSchemaV4.self,
        toVersion: MasterMachinistSchemaV5.self
    )

    /// V2 only adds material drill fields with defaults, so a lightweight migration is enough.
    static let v1ToV2 = MigrationStage.lightweight(
        fromVersion: MasterMachinistSchemaV1.self,
        toVersion: MasterMachinistSchemaV2.self
    )

    /// What a V2 tool and material carry into V3, read before the store changes shape.
    struct ToolCarry {
        var threadSize: String
        var threadSeries: String
        var tapDrillInches: Double?
        var tapDrillName: String
    }

    struct MaterialCarry {
        var tapDrillInches: Double?
        var tapDrillName: String
    }

    static var toolCarry: [UUID: ToolCarry] = [:]
    static var materialCarry: [UUID: MaterialCarry] = [:]

    /// V3 drops form taps and chart edits. Before the change, each tool's cut drill and thread
    /// text are read. After it, they are written to the new fields: "1/4-20 UNC" becomes size
    /// "1/4-20" and type UNC, and the cut drill becomes the tap drill. A form-only tap keeps no drill.
    static let v2ToV3 = MigrationStage.custom(
        fromVersion: MasterMachinistSchemaV2.self,
        toVersion: MasterMachinistSchemaV3.self,
        willMigrate: { context in
            MasterMachinistMigrationPlan.toolCarry = [:]
            MasterMachinistMigrationPlan.materialCarry = [:]
            let tools = try context.fetch(FetchDescriptor<MasterMachinistSchemaV2.SDTool>())
            for tool in tools {
                let split = ThreadName.split(tool.threadDesignation)
                MasterMachinistMigrationPlan.toolCarry[tool.id] = MasterMachinistMigrationPlan.ToolCarry(
                    threadSize: split.size,
                    threadSeries: split.series?.rawValue ?? "",
                    tapDrillInches: tool.hasCutDrill && tool.cutDrillInches > 0 ? tool.cutDrillInches : nil,
                    tapDrillName: tool.hasCutDrill && tool.cutDrillInches > 0 ? tool.cutDrillName : ""
                )
            }
            let materials = try context.fetch(FetchDescriptor<MasterMachinistSchemaV2.SDMaterial>())
            for material in materials where material.hasDrill && material.drillInches > 0 {
                MasterMachinistMigrationPlan.materialCarry[material.id] = MasterMachinistMigrationPlan.MaterialCarry(tapDrillInches: material.drillInches, tapDrillName: material.drillName)
            }
        },
        didMigrate: { context in
            let tools = try context.fetch(FetchDescriptor<MasterMachinistSchemaV3.SDTool>())
            for tool in tools {
                guard let carry = MasterMachinistMigrationPlan.toolCarry[tool.id] else { continue }
                tool.threadSize = carry.threadSize
                tool.threadSeriesRaw = carry.threadSeries
                tool.tapDrillInches = carry.tapDrillInches
                tool.tapDrillName = carry.tapDrillName
            }
            let materials = try context.fetch(FetchDescriptor<MasterMachinistSchemaV3.SDMaterial>())
            for material in materials {
                guard let carry = MasterMachinistMigrationPlan.materialCarry[material.id] else { continue }
                material.tapDrillInches = carry.tapDrillInches
                material.tapDrillName = carry.tapDrillName
            }
            try context.save()
            MasterMachinistMigrationPlan.toolCarry = [:]
            MasterMachinistMigrationPlan.materialCarry = [:]
        }
    )
}

extension MasterMachinistMigrationPlan {
    /// What a V3 tool carries into V4, read before the store changes shape.
    struct V4ToolCarry {
        var kind: String
        var depth: Double
        var width: Double
        var peck: Double
        var threadPercent: Double
    }

    static var v4ToolCarry: [UUID: V4ToolCarry] = [:]
    static var v4MaterialPercent: [UUID: Double] = [:]

    /// V4 saves a thread percent instead of a tap drill, and keeps DOC, WOC, and peck on each material.
    /// Before the change, each tap's drill becomes the percent it gives, and each tool's DOC, WOC, and peck are
    /// read. After it, those values go to the tool and to every one of its materials. A tap with no drill gets 75%.
    static let v3ToV4 = MigrationStage.custom(
        fromVersion: MasterMachinistSchemaV3.self,
        toVersion: MasterMachinistSchemaV4.self,
        willMigrate: { context in
            MasterMachinistMigrationPlan.v4ToolCarry = [:]
            MasterMachinistMigrationPlan.v4MaterialPercent = [:]
            let tools = try context.fetch(FetchDescriptor<MasterMachinistSchemaV3.SDTool>())
            for tool in tools {
                let percent = TapChart.percent(forDrill: tool.tapDrillInches, majorInches: tool.majorDiameterInches, pitchInches: tool.pitchInches)
                MasterMachinistMigrationPlan.v4ToolCarry[tool.id] = MasterMachinistMigrationPlan.V4ToolCarry(
                    kind: tool.kindRaw,
                    depth: tool.depthOfCutInches,
                    width: tool.widthOfCutInches,
                    peck: tool.peckInches,
                    threadPercent: percent ?? TapChart.cutTargetPercent
                )
                for material in tool.materials {
                    if let own = TapChart.percent(forDrill: material.tapDrillInches, majorInches: tool.majorDiameterInches, pitchInches: tool.pitchInches) {
                        MasterMachinistMigrationPlan.v4MaterialPercent[material.id] = own
                    }
                }
            }
        },
        didMigrate: { context in
            let tools = try context.fetch(FetchDescriptor<MasterMachinistSchemaV4.SDTool>())
            for tool in tools {
                guard let carry = MasterMachinistMigrationPlan.v4ToolCarry[tool.id] else { continue }
                tool.threadPercent = carry.threadPercent
                tool.tapTypeRaw = TapType.straight.rawValue
                for material in tool.materials {
                    switch carry.kind {
                    case ToolKind.endMill.rawValue:
                        material.depthOfCutInches = carry.depth
                        material.widthOfCutInches = carry.width
                    case ToolKind.drill.rawValue:
                        material.depthOfCutInches = carry.depth
                        material.peckInches = carry.peck
                    default:
                        material.threadPercent = MasterMachinistMigrationPlan.v4MaterialPercent[material.id]
                    }
                }
            }
            try context.save()
            MasterMachinistMigrationPlan.v4ToolCarry = [:]
            MasterMachinistMigrationPlan.v4MaterialPercent = [:]
        }
    )
}

enum MasterMachinistSchema {
    typealias Current = MasterMachinistSchemaV7
}
