import XCTest
@testable import MachinistCore

final class SpeedFeedTests: XCTestCase {
    private let endMill = SpeedFeedInput(kind: .mill, millCut: .endMill, diameter: 0.25, flutes: 3,
                                         surfaceFeetPerMinute: 1000, chip: 0.004, depthOfCut: 0.25, widthOfCut: 0.1,
                                         unitPower: 0.3)
    private let trm20 = MachineProfile(name: "TRM20", limits: MachineLimits(maxRPM: 10000, maxHorsepower: 20), type: .vmc, maxIPM: 150)

    func testMachineKind() {
        XCTAssertEqual(SpeedFeedMachineKind.of(.lathe), .lathe)
        for type in MachineType.allCases where type != .lathe {
            XCTAssertEqual(SpeedFeedMachineKind.of(type), .mill)
        }
    }

    func testOverMachineIsReportedNotChanged() throws {
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: endMill, machine: trm20))
        XCTAssertEqual(r.rpm, 1000 * 12 / (Double.pi * 0.25), accuracy: 1e-6)
        XCTAssertEqual(r.feed, r.rpm * 3 * 0.004, accuracy: 1e-6)
        XCTAssertEqual(r.issues.map(\.reason), [.maxRPM, .maxIPM])
        XCTAssertTrue(r.isOver(.maxRPM))
        XCTAssertTrue(r.fitted.isEmpty)
        XCTAssertEqual(r.issues[0].text(machineName: "TRM20", unit: .inch), "RPM 15,279, max is 10,000.")
        XCTAssertEqual(r.issues[1].text(machineName: "TRM20", unit: .inch), "Feed 183.3 ipm, max is 150.0 ipm.")
    }

    func testFitToMachine() throws {
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: endMill, machine: trm20, fit: true))
        XCTAssertEqual(r.rpm, 10000)
        // Chip load kept at 10,000 RPM is 120 ipm, under the 150 max.
        XCTAssertEqual(r.feed, 120, accuracy: 1e-6)
        XCTAssertEqual(r.fitted, [.maxRPM])
        XCTAssertTrue(r.issues.isEmpty)
    }

    func testNoMachineNoIssues() throws {
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: endMill, machine: nil))
        XCTAssertTrue(r.issues.isEmpty)
        XCTAssertNil(r.availableHorsepower)
    }

    func testTapFeedIsPitchTimesRPM() throws {
        let tap = SpeedFeedInput(kind: .mill, millCut: .tap, diameter: 0.25, surfaceFeetPerMinute: 60, pitch: 0.05)
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: tap, machine: nil))
        XCTAssertEqual(r.rpm, 916.73, accuracy: 0.01)
        XCTAssertEqual(r.feed, r.rpm * 0.05, accuracy: 1e-9)
        XCTAssertNil(r.horsepower)
    }

    func testLatheTurnOverMaxRPM() throws {
        let trl16 = MachineProfile(name: "TRL16", limits: MachineLimits(maxRPM: 4000, maxHorsepower: 15), type: .lathe)
        let turn = SpeedFeedInput(kind: .lathe, latheCut: .turn, diameter: 0.5, surfaceFeetPerMinute: 600, chip: 0.008, depthOfCut: 0.05)
        let free = try XCTUnwrap(SpeedFeedMath.solve(input: turn, machine: trl16))
        XCTAssertEqual(free.rpm, 4583.66, accuracy: 0.01)
        XCTAssertEqual(free.issues.map(\.reason), [.maxRPM])
        let fit = try XCTUnwrap(SpeedFeedMath.solve(input: turn, machine: trl16, fit: true))
        XCTAssertEqual(fit.rpm, 4000)
        XCTAssertEqual(fit.feed, 32, accuracy: 1e-9)
        XCTAssertTrue(fit.issues.isEmpty)
    }

    func testLatheThreadFeedIsPitchAndFitLowersRPM() throws {
        let lathe = MachineProfile(name: "L", limits: MachineLimits(maxRPM: 4000), type: .lathe, maxIPM: 50)
        let thread = SpeedFeedInput(kind: .lathe, latheCut: .thread, diameter: 1, surfaceFeetPerMinute: 300, pitch: 1.0 / 13)
        let free = try XCTUnwrap(SpeedFeedMath.solve(input: thread, machine: lathe))
        XCTAssertEqual(free.feedPerRev, 1.0 / 13, accuracy: 1e-12)
        XCTAssertEqual(free.feed, free.rpm / 13, accuracy: 1e-9)
        XCTAssertEqual(free.issues.map(\.reason), [.maxIPM])
        let fit = try XCTUnwrap(SpeedFeedMath.solve(input: thread, machine: lathe, fit: true))
        XCTAssertEqual(fit.feedPerRev, 1.0 / 13, accuracy: 1e-12)
        XCTAssertEqual(fit.feed, 50, accuracy: 1e-9)
        XCTAssertEqual(fit.rpm, 650, accuracy: 1e-9)
        XCTAssertTrue(fit.issues.isEmpty)
    }

    func testImperialThread() throws {
        let t = try XCTUnwrap(ThreadMath.solve(ThreadInput(standard: .imperial, side: .outside, major: 0.25, pitch: 0.05)))
        XCTAssertEqual(t.size?.designation, "1/4-20 UNC")
        XCTAssertEqual(t.threadsPerInch, 20, accuracy: 1e-9)
        XCTAssertEqual(t.percent, 75)
        XCTAssertEqual(t.tapDrill, 0.25 - 75 * 0.05 / 76.98, accuracy: 1e-12)
        XCTAssertEqual(SpeedFeedText.length(t.tapDrill, .inch), "0.2013")
        XCTAssertEqual(t.depth, 0.61343 * 0.05, accuracy: 1e-12)
        XCTAssertEqual(t.minor, 0.25 - 2 * 0.61343 * 0.05, accuracy: 1e-12)
        XCTAssertEqual(t.drills?.inch.drill.name, "#7")
    }

    func testMetricThreadAndLinks() throws {
        let m10 = try XCTUnwrap(ThreadMath.sizes(.metric).first { $0.designation.hasPrefix("M10 ") && abs($0.pitchInches - 1.5 / 25.4) < 1e-9 })
        var input = ThreadInput(standard: .metric, side: .inside, major: m10.majorInches, pitch: m10.pitchInches)
        let t = try XCTUnwrap(ThreadMath.solve(input))
        XCTAssertEqual(t.size?.id, m10.id)
        XCTAssertEqual(SpeedFeedText.length(t.tapDrill, .metric), "8.539")
        XCTAssertEqual(t.depth, 0.54127 * m10.pitchInches, accuracy: 1e-12)

        // A typed tap drill drives the percent.
        input.tapDrill = 8.5 / 25.4
        let drilled = try XCTUnwrap(ThreadMath.solve(input))
        XCTAssertEqual(drilled.percent, (10 - 8.5) / 25.4 * 76.98 / m10.pitchInches, accuracy: 1e-9)

        // A typed minor drives the depth.
        input.minor = 8.0 / 25.4
        let minor = try XCTUnwrap(ThreadMath.solve(input))
        XCTAssertEqual(minor.depth, 1.0 / 25.4, accuracy: 1e-12)

        // A pitch that matches no size is Custom.
        input.pitch = 1.3 / 25.4
        XCTAssertNil(try XCTUnwrap(ThreadMath.solve(input)).size)
    }

    func testInfoWithYourNumbers() throws {
        let input = SpeedFeedInput(kind: .mill, millCut: .endMill, diameter: 0.5, flutes: 4, surfaceFeetPerMinute: 1000, chip: 0.004,
                                   depthOfCut: 0.5, widthOfCut: 0.2)
        let r = try XCTUnwrap(SpeedFeedMath.solve(input: input, machine: nil))
        let context = SpeedFeedInfoContext(unit: .inch, input: input, result: r, thread: nil, threadStandard: .imperial,
                                           threadSide: .outside, machine: nil, sources: [.chipLoad: "6061-T6 saved on this tool."])
        let rpm = SpeedFeedExplain.info(.rpm, context)
        XCTAssertEqual(rpm.numbers, "1000 × 12 ÷ (3.1416 × 0.5000) = 7,639")
        let chip = SpeedFeedExplain.info(.chipLoad, context)
        XCTAssertEqual(chip.source, "6061-T6 saved on this tool.")
        XCTAssertEqual(chip.numbers, "7,639 × 4 × 0.0040 = 122.2 ipm")
        for field in SpeedFeedField.allCases {
            XCTAssertFalse(SpeedFeedExplain.info(field, context).what.isEmpty, field.rawValue)
        }
    }
}
