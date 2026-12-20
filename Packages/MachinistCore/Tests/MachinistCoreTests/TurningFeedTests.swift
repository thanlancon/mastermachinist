import XCTest
@testable import MachinistCore

final class TurningFeedTests: XCTestCase {
    /// 2 in bar of 1018 at 600 SFM, 0.010 per rev, 0.100 deep per side, 1 hp per in³/min.
    private let bar = TurningInput(diameter: 2, surfaceFeetPerMinute: 600, feedPerRev: 0.010, depthOfCut: 0.1,
                                   lengthOfCut: 3, noseRadius: 1.0 / 32, unitPower: 1.0)

    private var freeRPM: Double { (600 * 12 / (Double.pi * 2)).rounded() }

    func testNoMachine() throws {
        let r = try XCTUnwrap(TurningMath.solve(input: bar, machine: nil))
        XCTAssertEqual(r.rpm, freeRPM, accuracy: 1e-9)
        // The surface speed really run at the whole RPM.
        XCTAssertEqual(r.surfaceFeetPerMinute, 600, accuracy: 0.1)
        XCTAssertEqual(r.feedRate, freeRPM * 0.010, accuracy: 1e-9)
        // π × mean diameter × depth × feed rate.
        XCTAssertEqual(r.removalRate, Double.pi * 1.9 * 0.1 * r.feedRate, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.horsepower), r.removalRate, accuracy: 1e-9)
        XCTAssertEqual(r.finishDiameter, 1.8, accuracy: 1e-12)
        XCTAssertEqual(r.finishRPM, 1273)
        XCTAssertEqual(try XCTUnwrap(r.cutMinutes), 3 / r.feedRate, accuracy: 1e-12)
        XCTAssertEqual(try XCTUnwrap(r.roughnessRa), 0.0001, accuracy: 1e-12)
        XCTAssertTrue(r.limitedBy.isEmpty)
        XCTAssertTrue(r.warnings.isEmpty, "\(r.warnings)")
    }

    func testMaxRPMHoldsFeedPerRev() throws {
        let lathe = MachineProfile(name: "Lathe", limits: MachineLimits(maxRPM: 1000), type: .lathe)
        let r = try XCTUnwrap(TurningMath.solve(input: bar, machine: lathe))
        XCTAssertEqual(r.rpm, 1000)
        XCTAssertEqual(r.feedPerRev, 0.010, accuracy: 1e-12)
        XCTAssertEqual(r.surfaceFeetPerMinute, 1000 * Double.pi * 2 / 12, accuracy: 1e-9)
        XCTAssertEqual(r.targetSurfaceFeetPerMinute, 600)
        XCTAssertEqual(r.materialRPM, freeRPM, accuracy: 1e-9)
        XCTAssertEqual(r.limitedBy, [.maxRPM])
    }

    func testPowerLowersFeed() throws {
        let lathe = MachineProfile(name: "Lathe", limits: MachineLimits(maxRPM: 4000, maxHorsepower: 2), type: .lathe)
        let r = try XCTUnwrap(TurningMath.solve(input: bar, machine: lathe))
        XCTAssertEqual(try XCTUnwrap(r.horsepower), 2, accuracy: 1e-9)
        XCTAssertLessThan(r.feedPerRev, 0.010)
        XCTAssertEqual(r.limitedBy, [.power])
        XCTAssertTrue(r.warnings.isEmpty, "\(r.warnings)")
    }

    func testTypedValuesKept() throws {
        let lathe = MachineProfile(name: "Lathe", limits: MachineLimits(maxRPM: 4000, maxHorsepower: 2), type: .lathe)
        let manual = TurningManual(feedPerRev: 0.012, depthOfCut: 0.05)
        let r = try XCTUnwrap(TurningMath.solve(input: bar, machine: lathe, manual: manual))
        XCTAssertEqual(r.feedPerRev, 0.012)
        XCTAssertEqual(r.depthOfCut, 0.05)
        XCTAssertTrue(r.limitedBy.isEmpty)

        let typedRPM = try XCTUnwrap(TurningMath.solve(input: bar, machine: lathe, manual: TurningManual(surfaceFeetPerMinute: 900, rpm: 5000)))
        XCTAssertEqual(typedRPM.rpm, 5000)
        XCTAssertTrue(typedRPM.warnings.contains { $0.contains("over the machine's max") })

        let typedSFM = try XCTUnwrap(TurningMath.solve(input: bar, machine: nil, manual: TurningManual(surfaceFeetPerMinute: 900)))
        XCTAssertEqual(typedSFM.rpm, (900 * 12 / (Double.pi * 2)).rounded())
    }

    func testWarnings() throws {
        var deep = bar
        deep.depthOfCut = 1.2
        XCTAssertTrue(try XCTUnwrap(TurningMath.solve(input: deep, machine: nil)).warnings.contains { $0.contains("radius") })
        var coarse = bar
        coarse.feedPerRev = 0.03
        XCTAssertTrue(try XCTUnwrap(TurningMath.solve(input: coarse, machine: nil)).warnings.contains { $0.contains("nose radius") })
        var noSpeed = bar
        noSpeed.surfaceFeetPerMinute = 0
        let r = try XCTUnwrap(TurningMath.solve(input: noSpeed, machine: nil))
        XCTAssertEqual(r.rpm, 0)
        XCTAssertTrue(r.warnings.contains { $0.contains("no turning speed") })
        XCTAssertNil(TurningMath.solve(input: TurningInput(diameter: 0, surfaceFeetPerMinute: 600, feedPerRev: 0.01, depthOfCut: 0.1), machine: nil))
    }

    func testStartingValuesFromMaterial() throws {
        let steel = try XCTUnwrap(CutMaterialLibrary.preset(id: "st-1018"))
        let rough = TurningInput.starting(material: steel, insert: .carbide, operation: .rough, diameter: 2)
        XCTAssertEqual(rough.surfaceFeetPerMinute, 600)
        XCTAssertEqual(rough.feedPerRev, 0.010, accuracy: 1e-12)
        XCTAssertEqual(rough.depthOfCut, 0.1)
        let finish = TurningInput.starting(material: steel, insert: .hss, operation: .finish, diameter: 2)
        XCTAssertEqual(finish.surfaceFeetPerMinute, 120 * 1.2, accuracy: 1e-9)
        XCTAssertEqual(finish.feedPerRev, 0.005, accuracy: 1e-12)
        XCTAssertEqual(finish.depthOfCut, 0.025)
    }

    func testProgram() throws {
        let lathe = MachineProfile(name: "TRL16", limits: MachineLimits(maxRPM: 4000), type: .lathe)
        let r = try XCTUnwrap(TurningMath.solve(input: bar, machine: lathe))
        XCTAssertEqual(TurningMath.program(result: r, machine: lathe, unit: .inch), "G50 S4000\nG96 S600 M3\nG99 F.01")
        XCTAssertEqual(TurningMath.program(result: r, machine: nil, unit: .metric), "G96 S183 M3\nG99 F.254")
        XCTAssertEqual(TurningMath.program(result: r, machine: lathe, unit: .inch, fixedRPM: true), "G97 S\(Int(r.rpm.rounded())) M3\nG99 F.01")
    }
}
