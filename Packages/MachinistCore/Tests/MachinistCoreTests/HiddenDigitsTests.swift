import XCTest
@testable import MachinistCore

/// What you see is what is used: values filled in for you are rounded to the digits shown,
/// and RPM is a whole number, so the feed is the numbers on screen multiplied out (as NX does).
final class HiddenDigitsTests: XCTestCase {
    private func aluminum() throws -> CutMaterialValues {
        try XCTUnwrap(CutMaterialLibrary.preset(id: "al-6061"))
    }

    /// Kevin's #2 drill: D 0.221, HSS, aluminum 6061 at 250 SFM. NX: 4321 RPM × 0.0035 = 15.1235 IPM.
    func testNumberTwoDrillMatchesNX() throws {
        let start = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .drill, diameterInches: 0.221, flutes: 1, pitchInches: 0,
                                                                 toolMaterial: .hss, material: aluminum()))
        XCTAssertEqual(start.surfaceFeetPerMinute, 250)
        XCTAssertEqual(start.chipInches, 0.0035, accuracy: 1e-12)
        XCTAssertEqual(start.peckInches ?? 0, 0.221, accuracy: 1e-12)
        let derived = CuttingMath.derive(kind: .drill, diameterInches: 0.221, flutes: 1, pitchInches: 0,
                                         inputs: CuttingInputs(surfaceFeetPerMinute: start.surfaceFeetPerMinute, chipInches: start.chipInches))
        XCTAssertEqual(derived.rpm, 4321)
        XCTAssertEqual(derived.inchesPerMinute ?? 0, 15.1235, accuracy: 1e-9)

        // The unrounded value is still there for cleaning up old saves.
        let exact = try XCTUnwrap(ToolSpeedDefaultsMath.exactDefaults(kind: .drill, diameterInches: 0.221, flutes: 1, pitchInches: 0,
                                                                      toolMaterial: .hss, material: aluminum()))
        XCTAssertEqual(exact.chipInches, 0.008 * 0.221 / 0.5, accuracy: 1e-12)
    }

    func testMetricRoundsToShownMillimetres() throws {
        let start = try XCTUnwrap(ToolSpeedDefaultsMath.defaults(kind: .drill, diameterInches: 0.221, flutes: 1, pitchInches: 0,
                                                                 toolMaterial: .hss, material: aluminum(), unit: .metric))
        let mm = UnitConversion.millimeters(inches: start.chipInches)
        XCTAssertEqual(mm, (mm * 1000).rounded() / 1000, accuracy: 1e-9)
        XCTAssertEqual(mm, 0.090, accuracy: 1e-9)
        let mpm = UnitConversion.metersPerMinute(surfaceFeetPerMinute: start.surfaceFeetPerMinute)
        XCTAssertEqual(mpm, mpm.rounded(), accuracy: 1e-9)
        XCTAssertEqual(ShownNumber.length(0.0625, .inch), 0.0625)
        XCTAssertEqual(ShownNumber.length(0.06252, .inch), 0.0625, accuracy: 1e-12)
        XCTAssertEqual(ShownNumber.surface(225.4, .inch), 225)
    }

    func testOldSavedDefaultsAreRoundedButTypedValuesStay() throws {
        let exact = try XCTUnwrap(ToolSpeedDefaultsMath.exactDefaults(kind: .drill, diameterInches: 0.221, flutes: 1, pitchInches: 0,
                                                                      toolMaterial: .hss, material: aluminum()))
        var untouched = MaterialSnapshot(id: UUID(), name: "Aluminum 6061-T6", surfaceFeetPerMinute: exact.surfaceFeetPerMinute,
                                         chipInches: exact.chipInches, peckInches: 0.221, sourceID: "al-6061")
        XCTAssertTrue(ToolSpeedDefaultsMath.roundUntouchedDefaults(&untouched, exact: exact, unit: .inch))
        XCTAssertEqual(untouched.chipInches, 0.0035, accuracy: 1e-12)
        XCTAssertEqual(untouched.surfaceFeetPerMinute, 250)

        var typed = MaterialSnapshot(id: UUID(), name: "Aluminum 6061-T6", surfaceFeetPerMinute: 300,
                                     chipInches: 0.00347, peckInches: 0.1, sourceID: "al-6061")
        XCTAssertFalse(ToolSpeedDefaultsMath.roundUntouchedDefaults(&typed, exact: exact, unit: .inch))
        XCTAssertEqual(typed.chipInches, 0.00347)
        XCTAssertEqual(typed.surfaceFeetPerMinute, 300)

        // Running it again changes nothing.
        XCTAssertFalse(ToolSpeedDefaultsMath.roundUntouchedDefaults(&untouched, exact: exact, unit: .inch))
    }

    func testSpeedAndFeedUsesWholeRPM() {
        let input = SpeedFeedInput(kind: .mill, millCut: .drill, diameter: 0.221, flutes: 1, surfaceFeetPerMinute: 250, chip: 0.0035)
        let result = SpeedFeedMath.solve(input: input, machine: nil)
        XCTAssertEqual(result?.rpm, 4321)
        XCTAssertEqual(result?.feed ?? 0, 15.1235, accuracy: 1e-9)

        let turn = SpeedFeedInput(kind: .lathe, latheCut: .turn, diameter: 2, surfaceFeetPerMinute: 600, chip: 0.01)
        let lathe = SpeedFeedMath.solve(input: turn, machine: nil)
        XCTAssertEqual(lathe?.rpm, 1146)
        XCTAssertEqual(lathe?.feed ?? 0, 11.46, accuracy: 1e-9)
    }
}
