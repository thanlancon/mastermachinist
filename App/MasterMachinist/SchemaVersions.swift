import Foundation
import SwiftData

/// Saved-data versions. Version 1 is the model build 1.0 (1) shipped with.
///
/// To change a stored model in a later release:
/// 1. Copy the current model classes into a new `MasterMachinistSchemaV2` enum
///    (as nested types) and make the changes there.
/// 2. Add V2 to `MasterMachinistMigrationPlan.schemas` and a stage from V1 to V2
///    (`.lightweight` for added properties with defaults, `.custom` otherwise).
/// 3. Point `MasterMachinistSchema.current` at V2.
/// Never edit V1's model list after release: installed stores are matched against it.
enum MasterMachinistSchemaV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDChartEdit.self, SDPreference.self]
    }
}

enum MasterMachinistMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [MasterMachinistSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

enum MasterMachinistSchema {
    typealias Current = MasterMachinistSchemaV1
}
