import XCTest
@testable import MachinistCore

/// Export writes only what the user entered; everything still reads back the same.
final class ExportTests: XCTestCase {
    private func library() -> LibrarySnapshot {
        let endMill = ToolSnapshot(
            id: UUID(), kind: .endMill, name: "Half EM", maker: "OSG", diameterInches: 0.5, fluteCount: 3,
            createdAt: "2026-12-10T00:00:00Z", updatedAt: "2026-12-10T00:00:00Z",
            materials: [MaterialSnapshot(id: UUID(), name: "6061", surfaceFeetPerMinute: 1000, chipInches: 0.004,
                                         depthOfCutInches: 0.5, widthOfCutInches: 0.2, sourceID: "al-6061")]
        )
        let drill = ToolSnapshot(id: UUID(), kind: .drill, name: "#7", diameterInches: 0.201, toolMaterial: .hss)
        let tap = ToolSnapshot(id: UUID(), kind: .tap, name: "1/4-20", threadSize: "1/4-20", threadSeries: .unc,
                               majorDiameterInches: 0.25, pitchInches: 0.05)
        let machine = MachineProfile(id: "m1", name: "VF-2", limits: MachineLimits(maxRPM: 8100))
        return LibrarySnapshot(tools: [endMill, drill, tap], machines: [machine], manufacturers: ["OSG"])
    }

    func testJSONLeavesOutBlankAndUnusedFields() throws {
        let original = library()
        let data = try BackupCodec.encodeJSON(original)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let tools = try XCTUnwrap(object["tools"] as? [[String: Any]])
        let endMill = tools[0]
        for key in ["threadSize", "pitchInches", "majorDiameterInches", "threadPercent", "pointAngleDegrees",
                    "tapType", "coating", "notes", "toolNumber", "isFavorite", "toolMaterial"] {
            XCTAssertNil(endMill[key], "End mill export has \(key)")
        }
        XCTAssertEqual(endMill["maker"] as? String, "OSG")
        let material = try XCTUnwrap((endMill["materials"] as? [[String: Any]])?.first)
        XCTAssertNil(material["peckInches"])
        XCTAssertNil(material["notes"])
        XCTAssertNotNil(material["widthOfCutInches"])
        // A drill keeps its point angle; a tap keeps its thread percent.
        XCTAssertEqual(tools[1]["pointAngleDegrees"] as? Double, 118)
        XCTAssertEqual(tools[1]["toolMaterial"] as? String, "hss")
        XCTAssertNil(tools[1]["materials"])
        XCTAssertEqual(tools[2]["threadPercent"] as? Double, 75)
        XCTAssertNil(tools[2]["diameterInches"])
        let machine = try XCTUnwrap((object["machines"] as? [[String: Any]])?.first)
        XCTAssertNil(machine["travelX"])
        XCTAssertNil(machine["notes"])

        let decoded = try BackupCodec.decodeJSON(data)
        XCTAssertEqual(decoded.tools, original.tools)
        XCTAssertEqual(decoded.machines, original.machines)
    }

    func testCSVLeavesZerosBlankAndReadsBack() throws {
        let original = library()
        let csv = BackupCodec.encodeCSV(original)
        XCTAssertFalse(csv.contains(",false,"), "favorite=false should be blank")
        let decoded = try BackupCodec.decodeCSV(csv)
        XCTAssertEqual(decoded.tools, original.tools)
    }
}
