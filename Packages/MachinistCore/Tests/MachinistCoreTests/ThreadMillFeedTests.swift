import XCTest
@testable import MachinistCore

/// A thread mill feeds like NX: feed = RPM × flutes × FPT (not pitch × RPM like a tap).
final class ThreadMillFeedTests: XCTestCase {
    func testSpeedAndFeedThreadMillIsFlutesTimesChip() throws {
        let input = SpeedFeedInput(kind: .mill, millCut: .threadMill, diameter: 0.375, flutes: 3,
                                   surfaceFeetPerMinute: 400, chip: 0.002, pitch: 1.0 / 16)
        XCTAssertTrue(input.feedsPerTooth)
        XCTAssertFalse(input.feedFollowsPitch)
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: input, machine: nil))
        XCTAssertEqual(r.rpm, 4074)
        XCTAssertEqual(r.feed, 4074 * 3 * 0.002, accuracy: 1e-9)
        XCTAssertEqual(r.chip, 0.002, accuracy: 1e-12)
        XCTAssertNil(r.horsepower)

        // A typed feed works out the chip load.
        var typed = input
        typed.feed = 20
        let t = try XCTUnwrap(SpeedFeedMath.solve(input: typed, machine: nil))
        XCTAssertEqual(t.feed, 20, accuracy: 1e-9)
        XCTAssertEqual(t.chip, 20 / (4074.0 * 3), accuracy: 1e-12)
    }

    func testTapStillFollowsPitch() throws {
        let tap = SpeedFeedInput(kind: .mill, millCut: .tap, diameter: 0.25, flutes: 3, surfaceFeetPerMinute: 60, chip: 0.002, pitch: 0.05)
        XCTAssertTrue(tap.feedFollowsPitch)
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: tap, machine: nil))
        XCTAssertEqual(r.feed, r.rpm * 0.05, accuracy: 1e-9)
    }

    func testLibraryMathAndDefaults() throws {
        XCTAssertEqual(ToolType.threadMill.feedKind, .endMill)
        XCTAssertEqual(ToolType.threadMill.kind, .tap)
        XCTAssertEqual(ToolType.tap.feedKind, .tap)
        XCTAssertEqual(ToolType.spotDrill.feedKind, .drill)

        let aluminum = try XCTUnwrap(CutMaterialLibrary.preset(id: "al-6061"))
        let start = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .endMill, diameterInches: 0.5, flutes: 3, pitchInches: 0.05,
                                                                 toolMaterial: .carbide, material: aluminum, threadMill: true))
        XCTAssertEqual(start.surfaceFeetPerMinute, 1000)
        // The base chip load for a 1/2 in tool, no chip thinning; no DOC/WOC.
        XCTAssertEqual(start.chipInches, 0.004, accuracy: 1e-12)
        XCTAssertNil(start.widthOfCutInches)
        let derived = CuttingMath.derive(kind: ToolType.threadMill.feedKind, diameterInches: 0.5, flutes: 3, pitchInches: 0.05,
                                         inputs: CuttingInputs(surfaceFeetPerMinute: 1000, chipInches: 0.004))
        XCTAssertEqual(derived.rpm, 7639)
        XCTAssertEqual(derived.inchesPerMinute ?? 0, 7639 * 3 * 0.004, accuracy: 1e-9)
    }

    func testSavedThreadMillMovesToFeedPerTooth() throws {
        let oldTap = ToolSpeedDefaults(surfaceFeetPerMinute: 120, chipInches: 0)
        let start = ToolSpeedDefaults(surfaceFeetPerMinute: 1000, chipInches: 0.004)
        var untouched = MaterialSnapshot(id: UUID(), name: "Aluminum 6061-T6", surfaceFeetPerMinute: 120, chipInches: 0)
        XCTAssertTrue(ToolSpeedDefaultsMath.moveThreadMillToFeedPerTooth(&untouched, oldTap: oldTap, threadMill: start))
        XCTAssertEqual(untouched.surfaceFeetPerMinute, 1000)
        XCTAssertEqual(untouched.chipInches, 0.004)

        var typedSpeed = MaterialSnapshot(id: UUID(), name: "Aluminum 6061-T6", surfaceFeetPerMinute: 500, chipInches: 0)
        XCTAssertTrue(ToolSpeedDefaultsMath.moveThreadMillToFeedPerTooth(&typedSpeed, oldTap: oldTap, threadMill: start))
        XCTAssertEqual(typedSpeed.surfaceFeetPerMinute, 500)
        XCTAssertEqual(typedSpeed.chipInches, 0.004)

        var done = MaterialSnapshot(id: UUID(), name: "Aluminum 6061-T6", surfaceFeetPerMinute: 500, chipInches: 0.002)
        XCTAssertFalse(ToolSpeedDefaultsMath.moveThreadMillToFeedPerTooth(&done, oldTap: oldTap, threadMill: start))
    }
}
