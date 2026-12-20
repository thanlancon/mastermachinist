import XCTest
@testable import MachinistCore

final class ToolTypesTests: XCTestCase {
    func testThirtyTypesInNXGroups() {
        XCTAssertEqual(ToolType.allCases.count, 30)
        XCTAssertEqual(ToolType.types(for: .mill).count, 19)
        XCTAssertEqual(ToolType.types(for: .lathe).count, 11)
        XCTAssertEqual(ToolType.types(in: .millingCutters).count, 9)
        XCTAssertEqual(ToolType.types(in: .holeMaking).count, 10)
        // The three types from before 1.32 keep their saved text.
        XCTAssertEqual(ToolType.endMill.rawValue, ToolKind.endMill.rawValue)
        XCTAssertEqual(ToolType.drill.rawValue, ToolKind.drill.rawValue)
        XCTAssertEqual(ToolType.tap.rawValue, ToolKind.tap.rawValue)
        for kind in ToolKind.allCases {
            XCTAssertEqual(ToolType.base(kind).kind, kind)
        }
        for type in ToolType.allCases {
            XCTAssertEqual(Set(type.fields.map(\.key)).count, type.fields.count, "\(type) repeats a field")
            if type.machine == .lathe && type != .latheDrill {
                XCTAssertEqual(type.kind, .turning)
                XCTAssertNotNil(type.latheCut, "\(type) has no Speed & Feed operation")
            }
        }
    }

    func testSpecsRoundTripJSONAndCSV() throws {
        var tool = ToolSnapshot(id: UUID(), type: .odTurn, name: "CNMG 432")
        tool.set(.cornerRadius, number: 1.0 / 32)
        tool.set(.icSize, number: 0.5)
        tool.specs.set(.insertShape, text: "C 80°")
        tool.specs.set(.hand, text: "Right")
        tool.specs.set(.holder, text: "MCLNR; 16=4D")
        let library = LibrarySnapshot(tools: [tool])

        let json = try BackupCodec.encodeJSON(library)
        let back = try BackupCodec.decode(data: json)
        XCTAssertEqual(back.tools.first?.type, .odTurn)
        XCTAssertEqual(back.tools.first?.specs, tool.specs)

        let csv = BackupCodec.encodeCSV(library)
        let fromCSV = try BackupCodec.decodeCSV(csv)
        let read = try XCTUnwrap(fromCSV.tools.first)
        XCTAssertEqual(read.type, .odTurn)
        XCTAssertEqual(read.specs.number(.cornerRadius), 1.0 / 32, accuracy: 1e-12)
        XCTAssertEqual(read.specs.text(.insertShape), "C 80°")
        XCTAssertEqual(read.specs.text(.holder), "MCLNR, 16-4D", "; and = are replaced so the CSV reads back")
    }

    func testOldThreadMillingTapReadsAsThreadMill() throws {
        let json = #"{"format":"mastermachinist.library","version":3,"defaultUnit":"inch","customMaterials":[],"#
            + #""tools":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"tap","name":"TM","tapType":"threadMill","majorDiameterInches":0.25,"pitchInches":0.05}]}"#
        let library = try BackupCodec.decode(data: Data(json.utf8))
        let tool = try XCTUnwrap(library.tools.first)
        XCTAssertEqual(tool.type, .threadMill)
        XCTAssertEqual(tool.kind, .tap)
        XCTAssertEqual(tool.cuttingDiameterInches, 0.25, "No cutter diameter: RPM comes from the major")
    }

    func testTurningKeepsFeedPerRevWithoutRPM() {
        let derived = CuttingMath.derive(kind: .turning, diameterInches: 0, flutes: 0, pitchInches: 0,
                                         inputs: CuttingInputs(surfaceFeetPerMinute: 600, chipInches: 0.008))
        XCTAssertNil(derived.rpm)
        XCTAssertEqual(derived.inchesPerRevolution, 0.008)
        var tool = ToolSnapshot(id: UUID(), type: .odGroove, name: "Groove")
        tool.set(.width, number: 0.125)
        XCTAssertEqual(tool.cuttingDiameterInches, 0)
        XCTAssertTrue(LibraryText.toolIssues(tool).isEmpty, "A grooving tool needs no diameter")
    }

    func testSubtitleShowsTypeSizes() {
        var tool = ToolSnapshot(id: UUID(), type: .bullNose, name: "Bull")
        tool.diameterInches = 0.375
        tool.fluteCount = 3
        tool.set(.cornerRadius, number: 0.03)
        XCTAssertEqual(LibraryText.subtitle(for: tool, unit: .inch), "0.3750 in · Corner R 0.0300 in · 3 flutes · 0 materials")
        var face = ToolSnapshot(id: UUID(), type: .faceMill, name: "Face")
        face.diameterInches = 2
        face.fluteCount = 5
        face.pointAngleDegrees = 45
        XCTAssertEqual(LibraryText.subtitle(for: face, unit: .inch), "2.0000 in · 5 inserts · 45° · 0 materials")
        XCTAssertTrue(LibraryText.matches(face, query: "face mill"), "Search finds the type name")
    }

    func testLatheDefaultsComeFromTurningSpeeds() throws {
        let values = try XCTUnwrap(CutMaterialLibrary.presets.map(\.1).first { $0.turnCarbideSFM > 0 })
        let start = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .turning, diameterInches: 0, flutes: 0, pitchInches: 0,
                                                                 toolMaterial: .carbide, material: values))
        XCTAssertEqual(start.surfaceFeetPerMinute, values.turnCarbideSFM)
        XCTAssertEqual(start.chipInches, values.turnFeed)
    }
}
