import XCTest
import SwiftData
@testable import MasterMachinist

/// Opens a store written with the 1.0–1.2 model (V1) using the current model and migration plan.
final class MigrationTests: XCTestCase {
    func testV1StoreOpensWithV2AndKeepsTools() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV1.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let tool = MasterMachinistSchemaV1.SDTool()
            tool.kindRaw = "tap"
            tool.name = "10-32 tap"
            tool.majorDiameterInches = 0.19
            tool.pitchInches = 1.0 / 32
            context.insert(tool)
            let material = MasterMachinistSchemaV1.SDMaterial()
            material.name = "6061"
            material.surfaceFeetPerMinute = 50
            material.tool = tool
            context.insert(material)
            try context.save()
        }

        let schema = Schema(versionedSchema: MasterMachinistSchema.Current.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: MasterMachinistMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        let context = ModelContext(container)
        let tools = try context.fetch(FetchDescriptor<SDTool>())
        XCTAssertEqual(tools.map(\.name), ["10-32 tap"])
        let materials = try context.fetch(FetchDescriptor<SDMaterial>())
        XCTAssertEqual(materials.count, 1)
        XCTAssertEqual(materials.first?.name, "6061")
        XCTAssertEqual(materials.first?.surfaceFeetPerMinute, 50)
        XCTAssertEqual(materials.first?.hasDrill, false)
        XCTAssertEqual(materials.first?.tool?.name, "10-32 tap")

        // The new field saves and reads back.
        materials.first?.hasDrill = true
        materials.first?.drillInches = 0.161
        materials.first?.drillName = "#20"
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<SDMaterial>()).first?.drillName, "#20")
    }
}
