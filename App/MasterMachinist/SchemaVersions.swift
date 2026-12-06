import Foundation
import SwiftData
import MachinistCore

// Saved-data versions.
//
// V1 is the model builds 1.0 to 1.2 shipped with. V2 (1.3 and 1.4) adds a per-material tap drill.
// Their classes below are frozen copies: never edit them, because installed stores are matched against them.
// V3 (1.5) is the current model in Models.swift: one tap drill per tap (no form taps), thread size and
// type, an optional per-material tap drill, and no chart edits (the charts are read-only reference data).
//
// To change a stored model later:
// 1. Copy the current classes from Models.swift into a new frozen `MasterMachinistSchemaV3` body.
// 2. Change Models.swift, add `MasterMachinistSchemaV4` pointing at it, and add a V3 -> V4 stage.
// 3. Point `MasterMachinistSchema.Current` at V4.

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
}

enum MasterMachinistMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [MasterMachinistSchemaV1.self, MasterMachinistSchemaV2.self, MasterMachinistSchemaV3.self]
    }

    static var stages: [MigrationStage] {
        [v1ToV2, v2ToV3]
    }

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
            let tools = try context.fetch(FetchDescriptor<SDTool>())
            for tool in tools {
                guard let carry = MasterMachinistMigrationPlan.toolCarry[tool.id] else { continue }
                tool.threadSize = carry.threadSize
                tool.threadSeriesRaw = carry.threadSeries
                tool.tapDrillInches = carry.tapDrillInches
                tool.tapDrillName = carry.tapDrillName
            }
            let materials = try context.fetch(FetchDescriptor<SDMaterial>())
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

enum MasterMachinistSchema {
    typealias Current = MasterMachinistSchemaV3
}
