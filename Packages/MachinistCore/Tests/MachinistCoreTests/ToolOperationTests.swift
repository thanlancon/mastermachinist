import XCTest
@testable import MachinistCore

final class ToolOperationTests: XCTestCase {
    private let aluminum = CutMaterialLibrary.preset(id: "al-6061")!

    private func mill(_ type: ToolType, _ operation: ToolOperation?, _ d: Double = 0.5) throws -> ToolSpeedDefaults {
        try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .endMill, diameterInches: d, flutes: 3, pitchInches: 0, toolMaterial: .carbide,
                                                     material: aluminum, type: type, operation: operation))
    }

    func testEachOperationHasItsOwnCut() throws {
        // No operation (saved before 1.34) is the same as Profile.
        XCTAssertEqual(try mill(.endMill, nil), try mill(.endMill, .profile))
        let expected: [(ToolOperation, Double, Double)] = [
            (.facing, 0.05, 0.35), (.profile, 0.5, 0.2), (.slot, 0.25, 0.5), (.adaptive, 1, 0.05), (.finish, 0.5, 0.025),
            (.pocket, 0.25, 0.25), (.helical, 0.05, 0.5), (.plunge, 0.5, 0.25), (.finishFloor, 0.01, 0.25),
        ]
        for (operation, depth, width) in expected {
            let start = try mill(.endMill, operation)
            XCTAssertEqual(start.depthOfCutInches ?? 0, depth, accuracy: 1e-9, operation.title)
            XCTAssertEqual(start.widthOfCutInches ?? 0, width, accuracy: 1e-9, operation.title)
        }
        // A light width thins the chip, so the feed per tooth goes up; facing and slotting run the base chip.
        XCTAssertEqual(try mill(.endMill, .facing).chipInches, 0.004, accuracy: 1e-9)
        XCTAssertEqual(try mill(.endMill, .slot).chipInches, 0.004, accuracy: 1e-9)
        // Going down into the part starts at half feed.
        XCTAssertEqual(try mill(.endMill, .helical).chipInches, 0.002, accuracy: 1e-9)
        XCTAssertEqual(try mill(.endMill, .plunge).chipInches, 0.002, accuracy: 1e-9)
        XCTAssertGreaterThan(try mill(.endMill, .adaptive).chipInches, 0.006)
    }

    func testFaceMillDepthStaysWithinItsInserts() throws {
        XCTAssertEqual(ToolType.faceMill.operations.first, .facing)
        let facing = try mill(.faceMill, .facing, 3)
        XCTAssertEqual(facing.depthOfCutInches ?? 0, 0.1, accuracy: 1e-9)
        XCTAssertEqual(facing.widthOfCutInches ?? 0, 2.1, accuracy: 1e-9)
        XCTAssertEqual(try mill(.faceMill, .finish, 3).depthOfCutInches ?? 0, 0.02, accuracy: 1e-9)
    }

    func testLatheOperations() {
        let old = ToolSpeedDefaultsMath.turning(toolMaterial: .carbide, material: aluminum)
        XCTAssertEqual(old, ToolSpeedDefaultsMath.turning(toolMaterial: .carbide, material: aluminum, operation: .rough))
        let finish = ToolSpeedDefaultsMath.turning(toolMaterial: .carbide, material: aluminum, operation: .finish)
        XCTAssertEqual(finish.surfaceFeetPerMinute, old.surfaceFeetPerMinute * 1.2, accuracy: 1e-9)
        XCTAssertEqual(finish.chipInches, old.chipInches / 2, accuracy: 1e-9)
        XCTAssertEqual(finish.depthOfCutInches, 0.025)
        XCTAssertEqual(ToolSpeedDefaultsMath.turning(toolMaterial: .carbide, material: aluminum, operation: .facing).depthOfCutInches, 0.05)
        let semi = ToolSpeedDefaultsMath.turning(toolMaterial: .carbide, material: aluminum, operation: .semiFinish)
        XCTAssertEqual(semi.chipInches, old.chipInches * 0.75, accuracy: 1e-9)
        XCTAssertEqual(semi.depthOfCutInches, 0.05)
        XCTAssertEqual(ToolType.odTurn.latheCut(for: .finishFacing), .face)
        XCTAssertEqual(ToolType.odTurn.latheCut(for: .facing), .face)
        XCTAssertEqual(ToolType.odTurn.latheCut(for: .finish), .turn)
        XCTAssertTrue(ToolType.odTurn.fits(.face))
        XCTAssertFalse(ToolType.idTurn.fits(.face))
        XCTAssertFalse(ToolType.faceMill.fits(.face))
    }

    func testOnlyOperationsTheToolCanDo() {
        XCTAssertEqual(ToolType.endMill.operation(saved: "facing"), .facing)
        XCTAssertNil(ToolType.drill.operation(saved: "facing"))
        XCTAssertNil(ToolType.endMill.operation(saved: ""))
        XCTAssertNil(ToolType.endMill.operation(saved: "somethingNewer"))
        for type in [ToolType.drill, .tap, .reamer, .chamferMill, .threadMill, .odThread] { XCTAssertTrue(type.operations.isEmpty) }
    }

    func testBackupKeepsTheOperationAndSearchFindsIt() throws {
        var tool = ToolSnapshot(id: UUID(), kind: .endMill, name: "Half", diameterInches: 0.5, fluteCount: 3)
        tool.materials = [
            MaterialSnapshot(id: UUID(), name: "6061", surfaceFeetPerMinute: 1000, operation: "facing", machineID: "default-TRM20"),
            MaterialSnapshot(id: UUID(), name: "6061", surfaceFeetPerMinute: 900, sortIndex: 1),
        ]
        let library = LibrarySnapshot(tools: [tool])
        let json = try BackupCodec.decodeJSON(BackupCodec.encodeJSON(library))
        XCTAssertEqual(json.tools.first?.materials.map(\.operation), ["facing", ""])
        let csv = try BackupCodec.decodeCSV(BackupCodec.encodeCSV(library))
        XCTAssertEqual(csv.tools.first?.materials.map(\.operation), ["facing", ""])
        XCTAssertEqual(json.tools.first?.materials.map(\.machineID), ["default-TRM20", ""])
        XCTAssertEqual(csv.tools.first?.materials.map(\.machineID), ["default-TRM20", ""])
        XCTAssertTrue(LibraryText.matches(tool, query: "facing"))
        XCTAssertFalse(LibraryText.matches(tool, query: "slot"))
    }
}
