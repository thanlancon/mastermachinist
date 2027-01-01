import XCTest
@testable import MachinistCore

final class SpeedFeedSaveTests: XCTestCase {
    private let slow = MachineProfile(id: "m", name: "Slow", limits: MachineLimits(maxRPM: 6000, maxHorsepower: 0))

    private func saved(_ input: SpeedFeedInput, fit: Bool = false, machine: MachineProfile? = nil) -> SpeedFeedSaved? {
        SpeedFeedSaved(input: input, result: SpeedFeedMath.solve(input: input, machine: machine, fit: fit))
    }

    private let mill = SpeedFeedInput(diameter: 0.5, flutes: 4, surfaceFeetPerMinute: 1000, chip: 0.004, depthOfCut: 0.05, widthOfCut: 0.35)

    func testUnchangedNumbersSaveExactly() throws {
        let numbers = try XCTUnwrap(saved(mill))
        XCTAssertEqual(numbers.surfaceFeetPerMinute, 1000)
        XCTAssertEqual(numbers.chipInches, 0.004)
        XCTAssertEqual(numbers.depthOfCutInches, 0.05)
        XCTAssertEqual(numbers.widthOfCutInches, 0.35)
    }

    func testFittedAndTypedRPMSaveWhatRuns() throws {
        // Reopened on the tool, the saved speed gives the RPM that was on screen.
        func rpm(_ numbers: SpeedFeedSaved) -> Int? {
            CuttingMath.derive(kind: .endMill, diameterInches: 0.5, flutes: 4, pitchInches: 0,
                               inputs: CuttingInputs(surfaceFeetPerMinute: numbers.surfaceFeetPerMinute, chipInches: numbers.chipInches)).rpm
        }
        XCTAssertEqual(rpm(try XCTUnwrap(saved(mill, fit: true, machine: slow))), 6000)
        var typed = mill
        typed.rpm = 5000
        typed.feed = 100
        let numbers = try XCTUnwrap(saved(typed))
        XCTAssertEqual(rpm(numbers), 5000)
        XCTAssertEqual(numbers.chipInches, 0.005, accuracy: 1e-9)
    }

    func testDrillAndTap() throws {
        let drill = try XCTUnwrap(saved(SpeedFeedInput(millCut: .drill, diameter: 0.25, flutes: 2, surfaceFeetPerMinute: 250, chip: 0.004, depthOfCut: 1)))
        XCTAssertEqual(drill.chipInches, 0.004, accuracy: 1e-12)
        XCTAssertEqual(drill.depthOfCutInches, 0)
        let tap = try XCTUnwrap(saved(SpeedFeedInput(millCut: .tap, diameter: 0.25, surfaceFeetPerMinute: 60, pitch: 0.05)))
        XCTAssertEqual(tap.surfaceFeetPerMinute, 60)
        XCTAssertEqual(tap.chipInches, 0)
    }

    func testLatheSavesWithoutAPartDiameterAndKeepsItsSpeedWhenClamped() throws {
        var turn = SpeedFeedInput(kind: .lathe, surfaceFeetPerMinute: 1200, chip: 0.01, depthOfCut: 0.1)
        XCTAssertEqual(try XCTUnwrap(saved(turn)).surfaceFeetPerMinute, 1200)
        turn.diameter = 0.5
        let clamped = try XCTUnwrap(saved(turn, fit: true, machine: slow))
        XCTAssertEqual(clamped.surfaceFeetPerMinute, 1200)
        XCTAssertEqual(clamped.chipInches, 0.01, accuracy: 1e-9)
    }

    func testNothingToSave() {
        XCTAssertNil(saved(SpeedFeedInput(diameter: 0.5, flutes: 4)))
        var noFeed = mill
        noFeed.chip = 0
        XCTAssertNil(saved(noFeed))
    }

    func testToolTypesForACut() {
        XCTAssertEqual(ToolType.types(for: mill).first, .endMill)
        XCTAssertTrue(ToolType.types(for: mill).contains(.faceMill))
        XCTAssertEqual(ToolType.types(for: SpeedFeedInput(millCut: .threadMill)), [.threadMill])
        XCTAssertEqual(ToolType.types(for: SpeedFeedInput(millCut: .tap)), [.tap])
        XCTAssertEqual(ToolType.types(for: SpeedFeedInput(kind: .lathe, latheCut: .face)).first, .odTurn)
        XCTAssertEqual(ToolType.types(for: SpeedFeedInput(kind: .lathe, latheCut: .bore)).first, .idTurn)
        XCTAssertTrue(ToolType.latheDrill.runs(SpeedFeedInput(millCut: .drill)))
    }
}
