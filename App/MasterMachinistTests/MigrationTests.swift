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

    /// A 1.0–1.2 (V1) store opens through V2, V3, and V4 and keeps its tools. The cut drill becomes its thread %.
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
        XCTAssertEqual(tools.first?.threadPercent ?? 0, 76.4, accuracy: 1e-9)
        XCTAssertEqual(tools.first?.tapDrills?.inch.drill.name, "#21")
        XCTAssertEqual(tools.first?.tapType, .straight)
        let materials = try context.fetch(FetchDescriptor<SDMaterial>())
        XCTAssertEqual(materials.count, 1)
        XCTAssertEqual(materials.first?.name, "6061")
        XCTAssertEqual(materials.first?.surfaceFeetPerMinute, 50)
        XCTAssertNil(materials.first?.threadPercent)
        XCTAssertEqual(materials.first?.tool?.name, "10-32 tap")

        // The new fields save and read back.
        materials.first?.threadPercent = 71.4
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<SDMaterial>()).first?.threadPercent, 71.4)
    }

    /// A 1.3–1.4 (V2) store opens through V3 to V4: the cut drill becomes the thread % it gives, form tap
    /// data and chart edits are dropped, a material's own drill becomes its own thread %, and a form-only tap gets 75%.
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
            mill.depthOfCutInches = 0.25
            mill.widthOfCutInches = 0.1
            context.insert(mill)

            let millMaterial = MasterMachinistSchemaV2.SDMaterial()
            millMaterial.name = "6061"
            millMaterial.surfaceFeetPerMinute = 800
            millMaterial.tool = mill
            context.insert(millMaterial)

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
        XCTAssertEqual(quarter.threadPercent, 75.4, accuracy: 1e-9)
        XCTAssertEqual(quarter.tapDrills?.inch.drill.name, "#7")
        XCTAssertEqual(quarter.materials.count, 1)
        XCTAssertEqual(quarter.materials.first?.threadPercent ?? 0, 78.5, accuracy: 1e-9)

        let formOnly = try XCTUnwrap(tools[formOnlyID])
        XCTAssertEqual(formOnly.threadSize, "M6 × 1")
        XCTAssertNil(formOnly.threadSeries)
        XCTAssertEqual(formOnly.threadPercent, 75, "A form tap drill is not a cut tap drill, so the tap gets 75%")

        let mill = try XCTUnwrap(tools[millID])
        XCTAssertEqual(mill.kind, .endMill)
        XCTAssertEqual(mill.diameterInches, 0.5)
        XCTAssertEqual(mill.fluteCount, 4)
        XCTAssertEqual(mill.threadSize, "")
        XCTAssertNil(mill.tapDrills)
        XCTAssertEqual(mill.materials.first?.depthOfCutInches, 0.25)
        XCTAssertEqual(mill.materials.first?.widthOfCutInches, 0.1)
    }

    /// A 1.5–1.6 (V3) store opens with V4: each tap drill becomes the thread % it gives, and each tool's
    /// DOC, WOC, and peck move onto every one of its materials.
    func testV3StoreOpensWithV4AndMovesCutsToMaterials() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")
        let tapID = UUID()
        let drillID = UUID()
        let millID = UUID()
        let bareTapID = UUID()

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV3.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)

            let tap = MasterMachinistSchemaV3.SDTool()
            tap.id = tapID
            tap.kindRaw = "tap"
            tap.name = "Quarter"
            tap.threadSize = "1/4-20"
            tap.threadSeriesRaw = "unc"
            tap.majorDiameterInches = 0.25
            tap.pitchInches = 0.05
            tap.tapDrillInches = 0.201
            tap.tapDrillName = "#7"
            context.insert(tap)
            let own = MasterMachinistSchemaV3.SDMaterial()
            own.name = "304"
            own.tapDrillInches = 0.199
            own.tapDrillName = "#8"
            own.tool = tap
            context.insert(own)
            let shared = MasterMachinistSchemaV3.SDMaterial()
            shared.name = "6061"
            shared.sortIndex = 1
            shared.tool = tap
            context.insert(shared)

            let bare = MasterMachinistSchemaV3.SDTool()
            bare.id = bareTapID
            bare.kindRaw = "tap"
            bare.name = "No drill"
            bare.majorDiameterInches = 0.19
            bare.pitchInches = 1.0 / 32
            context.insert(bare)

            let drill = MasterMachinistSchemaV3.SDTool()
            drill.id = drillID
            drill.kindRaw = "drill"
            drill.name = "Q drill"
            drill.diameterInches = 0.332
            drill.depthOfCutInches = 1
            drill.peckInches = 0.1
            context.insert(drill)
            for name in ["304", "4140"] {
                let material = MasterMachinistSchemaV3.SDMaterial()
                material.name = name
                material.tool = drill
                context.insert(material)
            }

            let mill = MasterMachinistSchemaV3.SDTool()
            mill.id = millID
            mill.kindRaw = "endMill"
            mill.name = "Half"
            mill.diameterInches = 0.5
            mill.fluteCount = 4
            mill.depthOfCutInches = 0.25
            mill.widthOfCutInches = 0.05
            context.insert(mill)
            let millMaterial = MasterMachinistSchemaV3.SDMaterial()
            millMaterial.name = "6061"
            millMaterial.tool = mill
            context.insert(millMaterial)
            try context.save()
        }

        let context = try openCurrent(url)
        let tools = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<SDTool>()).map { ($0.id, $0) })
        XCTAssertEqual(tools.count, 4)

        let tap = try XCTUnwrap(tools[tapID])
        XCTAssertEqual(tap.threadPercent, 75.4, accuracy: 1e-9)
        XCTAssertEqual(tap.tapType, .straight)
        XCTAssertEqual(tap.tapDrills?.inch.drill.name, "#7")
        let tapMaterials = Dictionary(uniqueKeysWithValues: tap.materials.map { ($0.name, $0) })
        XCTAssertEqual(tapMaterials["304"]?.threadPercent ?? 0, 78.5, accuracy: 1e-9)
        XCTAssertNil(tapMaterials["6061"]?.threadPercent)
        XCTAssertEqual(tapMaterials["304"]?.depthOfCutInches, 0)

        XCTAssertEqual(tools[bareTapID]?.threadPercent, 75)

        let drill = try XCTUnwrap(tools[drillID])
        XCTAssertEqual(drill.materials.count, 2)
        XCTAssertEqual(drill.materials.map(\.depthOfCutInches), [1, 1])
        XCTAssertEqual(drill.materials.map(\.peckInches), [0.1, 0.1])
        XCTAssertEqual(drill.materials.map(\.widthOfCutInches), [0, 0])

        let mill = try XCTUnwrap(tools[millID])
        XCTAssertEqual(mill.materials.first?.depthOfCutInches, 0.25)
        XCTAssertEqual(mill.materials.first?.widthOfCutInches, 0.05)
        XCTAssertEqual(mill.materials.first?.peckInches, 0)
    }

    /// A 1.7 to 1.18 (V4) store opens with V5: tools become carbide, materials have no source.
    func testV4StoreOpensWithV5AsCarbide() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")
        let toolID = UUID()

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV4.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let mill = MasterMachinistSchemaV4.SDTool(id: toolID, kind: .endMill, name: "Half")
            mill.diameterInches = 0.5
            mill.fluteCount = 3
            context.insert(mill)
            let material = MasterMachinistSchemaV4.SDMaterial(name: "6061", surfaceFeetPerMinute: 800, chipInches: 0.004)
            material.depthOfCutInches = 0.25
            material.tool = mill
            context.insert(material)
            try context.save()
        }

        let context = try openCurrent(url)
        let tools = try context.fetch(FetchDescriptor<SDTool>())
        let mill = try XCTUnwrap(tools.first { $0.id == toolID })
        XCTAssertEqual(mill.toolMaterial, .carbide)
        XCTAssertEqual(mill.fluteCount, 3)
        let material = try XCTUnwrap(mill.materials.first)
        XCTAssertEqual(material.surfaceFeetPerMinute, 800)
        XCTAssertEqual(material.depthOfCutInches, 0.25)
        XCTAssertEqual(material.sourceMaterialID, "")
    }

    /// A 1.19 to 1.31 (V5) store opens with V6: end mills, drills, and taps keep their type and have no extra sizes.
    func testV5StoreOpensWithV6KeepingTypes() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")
        let millID = UUID()
        let tapID = UUID()

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV5.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let mill = MasterMachinistSchemaV5.SDTool(id: millID)
            mill.name = "Half"
            mill.diameterInches = 0.5
            mill.fluteCount = 3
            mill.toolMaterialRaw = "hss"
            context.insert(mill)
            let tap = MasterMachinistSchemaV5.SDTool(id: tapID)
            tap.kindRaw = "tap"
            tap.tapTypeRaw = "threadMill"
            tap.name = "1/4-20"
            tap.majorDiameterInches = 0.25
            tap.pitchInches = 0.05
            context.insert(tap)
            let material = MasterMachinistSchemaV5.SDMaterial()
            material.name = "6061"
            material.surfaceFeetPerMinute = 800
            material.tool = mill
            context.insert(material)
            try context.save()
        }

        let context = try openCurrent(url)
        let tools = try context.fetch(FetchDescriptor<SDTool>())
        let mill = try XCTUnwrap(tools.first { $0.id == millID })
        XCTAssertEqual(mill.toolType, .endMill)
        XCTAssertEqual(mill.toolMaterial, .hss)
        XCTAssertEqual(mill.fluteCount, 3)
        XCTAssertEqual(mill.specsRaw, "")
        XCTAssertEqual(mill.materials.first?.surfaceFeetPerMinute, 800)
        let tap = try XCTUnwrap(tools.first { $0.id == tapID })
        XCTAssertEqual(tap.kind, .tap)
        XCTAssertEqual(tap.toolType, .threadMill, "A thread milling tap shows as a Thread mill")
    }

    /// A 1.32 or 1.33 (V6) store opens with V7: sizes and speeds stay, and materials have no operation or machine yet.
    func testV6StoreOpensWithV7KeepingSpeeds() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.store")
        let specs = ToolSpecs(numbers: [ToolFieldKey.cornerRadius.rawValue: 0.0313])

        do {
            let schema = Schema(versionedSchema: MasterMachinistSchemaV6.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let tool = MasterMachinistSchemaV6.SDTool()
            tool.kindRaw = "odTurn"
            tool.name = "CNMG"
            tool.specsRaw = specs.stored
            context.insert(tool)
            let material = MasterMachinistSchemaV6.SDMaterial()
            material.name = "6061"
            material.surfaceFeetPerMinute = 800
            material.depthOfCutInches = 0.1
            material.sourceMaterialID = "al-6061"
            material.tool = tool
            context.insert(material)
            try context.save()
        }

        let context = try openCurrent(url)
        let tool = try XCTUnwrap(try context.fetch(FetchDescriptor<SDTool>()).first)
        XCTAssertEqual(tool.toolType, .odTurn)
        XCTAssertEqual(tool.specs.number(.cornerRadius), 0.0313)
        let material = try XCTUnwrap(tool.materials.first)
        XCTAssertEqual(material.surfaceFeetPerMinute, 800)
        XCTAssertEqual(material.depthOfCutInches, 0.1)
        XCTAssertEqual(material.sourceMaterialID, "al-6061")
        XCTAssertEqual(material.operationRaw, "")
        XCTAssertNil(material.operation)
        XCTAssertEqual(material.machineID, "")
        material.operationRaw = "finish"
        XCTAssertEqual(material.title, "6061 · Finish")
        material.operationRaw = "slot"
        XCTAssertNil(material.operation, "A lathe tool can't slot")
    }
}
