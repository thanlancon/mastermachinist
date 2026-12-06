import XCTest
import SwiftData
import MachinistCore
@testable import MasterMachinist

/// Opens stores written by older builds with the current model and migration plan.
final class MigrationTests: XCTestCase {
    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func openCurrent(_ url: URL) throws -> ModelContext {
        let schema = Schema(versionedSchema: MasterMachinistSchema.Current.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: MasterMachinistMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        return ModelContext(container)
    }

    /// A 1.0–1.2 (V1) store opens through V2 and V3 and keeps its tools and cut drill.
    func testV1StoreOpensWithCurrentModelAndKeepsTools() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV1.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let tool = MasterMachinistSchemaV1.SDTool()
            tool.kindRaw = "tap"
            tool.name = "10-32 tap"
            tool.threadDesignation = "#10-32 UNF"
            tool.majorDiameterInches = 0.19
            tool.pitchInches = 1.0 / 32
            tool.includesCut = true
            tool.hasCutDrill = true
            tool.cutDrillInches = 0.159
            tool.cutDrillName = "#21"
            context.insert(tool)
            let material = MasterMachinistSchemaV1.SDMaterial()
            material.name = "6061"
            material.surfaceFeetPerMinute = 50
            material.tool = tool
            context.insert(material)
            try context.save()
        }

        let context = try openCurrent(url)
        let tools = try context.fetch(FetchDescriptor<SDTool>())
        XCTAssertEqual(tools.map(\.name), ["10-32 tap"])
        XCTAssertEqual(tools.first?.threadSize, "#10-32")
        XCTAssertEqual(tools.first?.threadSeries, .unf)
        XCTAssertEqual(tools.first?.tapDrillInches ?? 0, 0.159, accuracy: 1e-12)
        XCTAssertEqual(tools.first?.tapDrillName, "#21")
        let materials = try context.fetch(FetchDescriptor<SDMaterial>())
        XCTAssertEqual(materials.count, 1)
        XCTAssertEqual(materials.first?.name, "6061")
        XCTAssertEqual(materials.first?.surfaceFeetPerMinute, 50)
        XCTAssertNil(materials.first?.tapDrillInches)
        XCTAssertEqual(materials.first?.tool?.name, "10-32 tap")

        // The new fields save and read back.
        materials.first?.tapDrillInches = 0.161
        materials.first?.tapDrillName = "#20"
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<SDMaterial>()).first?.tapDrillName, "#20")
    }

    /// A 1.3–1.4 (V2) store opens with V3: the cut drill becomes the tap drill, form tap data
    /// and chart edits are dropped, and a material's own drill is kept.
    func testV2StoreOpensWithV3AndKeepsDrills() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")
        let quarterID = UUID()
        let formOnlyID = UUID()
        let millID = UUID()

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV2.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)

            let quarter = MasterMachinistSchemaV2.SDTool()
            quarter.id = quarterID
            quarter.kindRaw = "tap"
            quarter.name = "Quarter twenty"
            quarter.threadDesignation = "1/4-20 UNC"
            quarter.majorDiameterInches = 0.25
            quarter.pitchInches = 0.05
            quarter.threadsPerInch = 20
            quarter.includesCut = true
            quarter.includesForm = true
            quarter.hasCutDrill = true
            quarter.cutDrillInches = 0.201
            quarter.cutDrillName = "#7"
            quarter.hasFormDrill = true
            quarter.formDrillInches = 0.228
            quarter.formDrillName = "#1"
            context.insert(quarter)

            let own = MasterMachinistSchemaV2.SDMaterial()
            own.name = "304"
            own.surfaceFeetPerMinute = 20
            own.hasDrill = true
            own.drillInches = 0.199
            own.drillName = "#8"
            own.tool = quarter
            context.insert(own)

            let formOnly = MasterMachinistSchemaV2.SDTool()
            formOnly.id = formOnlyID
            formOnly.kindRaw = "tap"
            formOnly.name = "M6 form"
            formOnly.threadDesignation = "M6 × 1"
            formOnly.majorDiameterInches = 6 / 25.4
            formOnly.pitchInches = 1 / 25.4
            formOnly.includesForm = true
            formOnly.hasFormDrill = true
            formOnly.formDrillInches = 5.55 / 25.4
            formOnly.formDrillName = "5.55 mm"
            context.insert(formOnly)

            let mill = MasterMachinistSchemaV2.SDTool()
            mill.id = millID
            mill.kindRaw = "endMill"
            mill.name = "Half inch EM"
            mill.diameterInches = 0.5
            mill.fluteCount = 4
            context.insert(mill)

            let edit = MasterMachinistSchemaV2.SDChartEdit()
            edit.rowID = "unc-cut-4-40"
            edit.isHidden = true
            context.insert(edit)
            try context.save()
        }

        let context = try openCurrent(url)
        let tools = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<SDTool>()).map { ($0.id, $0) })
        XCTAssertEqual(tools.count, 3)

        let quarter = try XCTUnwrap(tools[quarterID])
        XCTAssertEqual(quarter.name, "Quarter twenty")
        XCTAssertEqual(quarter.threadSize, "1/4-20")
        XCTAssertEqual(quarter.threadSeries, .unc)
        XCTAssertEqual(quarter.majorDiameterInches, 0.25)
        XCTAssertEqual(quarter.pitchInches, 0.05)
        XCTAssertEqual(quarter.tapDrillInches ?? 0, 0.201, accuracy: 1e-12)
        XCTAssertEqual(quarter.tapDrillName, "#7")
        XCTAssertEqual(quarter.materials.count, 1)
        XCTAssertEqual(quarter.materials.first?.tapDrillInches ?? 0, 0.199, accuracy: 1e-12)
        XCTAssertEqual(quarter.materials.first?.tapDrillName, "#8")

        let formOnly = try XCTUnwrap(tools[formOnlyID])
        XCTAssertEqual(formOnly.threadSize, "M6 × 1")
        XCTAssertNil(formOnly.threadSeries)
        XCTAssertNil(formOnly.tapDrillInches, "A form tap drill is not a cut tap drill")

        let mill = try XCTUnwrap(tools[millID])
        XCTAssertEqual(mill.kind, .endMill)
        XCTAssertEqual(mill.diameterInches, 0.5)
        XCTAssertEqual(mill.fluteCount, 4)
        XCTAssertEqual(mill.threadSize, "")
        XCTAssertNil(mill.tapDrillInches)
    }
}
