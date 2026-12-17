import XCTest
@testable import MachinistCore

final class MachineDefaultsTests: XCTestCase {
    private func shippedDefaults() throws -> [MachineProfile] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../../App/MasterMachinist/Reference/MachineSpecs.csv")
            .standardizedFileURL
        return MachineDefaults.parse(try String(contentsOf: url, encoding: .utf8))
    }

    func testShippedSpecs() throws {
        let machines = try shippedDefaults()
        XCTAssertEqual(machines.map(\.name), ["Makino F5", "TRM20", "MK4II", "TRL16"])
        XCTAssertEqual(Set(machines.map(\.id)).count, machines.count)
        let f5 = try XCTUnwrap(machines.first { $0.id == "default-MakinoF5" })
        XCTAssertEqual(f5.type, .vmc)
        XCTAssertEqual(f5.limits.maxRPM, 20000)
        XCTAssertEqual(f5.maxIPM, 787.4, accuracy: 0.01)
        XCTAssertEqual(f5.travelX * 25.4, 900, accuracy: 0.01)
        XCTAssertEqual(f5.travelY * 25.4, 500, accuracy: 0.01)
        XCTAssertEqual(f5.travelZ * 25.4, 450, accuracy: 0.01)
        let trl = try XCTUnwrap(machines.first { $0.name == "TRL16" })
        XCTAssertEqual(trl.type, .lathe)
        XCTAssertEqual(trl.limits.maxRPM, 4000)
        XCTAssertEqual(trl.limits.maxHorsepower, 15)
        XCTAssertEqual(machines.first { $0.name == "MK4II" }?.type, .mill)
        XCTAssertEqual(machines.first { $0.name == "TRM20" }?.spindleTaper, "CAT40")
    }

    func testParseSkipsRowsWithoutIdOrName() {
        let csv = "Name,ID,Max RPM,Extra\nMill,M1,\"8,000\",x\n,M2,100,\nNo id,,100,\n"
        let machines = MachineDefaults.parse(csv)
        XCTAssertEqual(machines.map(\.id), ["default-M1"])
        XCTAssertEqual(machines[0].limits.maxRPM, 8000)
        XCTAssertEqual(machines[0].type, .other)
    }

    func testMergeAddsOnceAndFillsBlanksOfSameName() {
        let spec = MachineProfile(id: "default-A", name: "Mill A", limits: MachineLimits(maxRPM: 10000, maxHorsepower: 20), spindleTaper: "CAT40")
        let other = MachineProfile(id: "default-B", name: "Lathe B", limits: MachineLimits(maxRPM: 4000))
        var mine = MachineProfile(id: "u1", name: " mill a ", limits: MachineLimits(maxRPM: 8000))
        mine.notes = "Mine"

        let first = MachineDefaults.merge([mine], defaults: [spec, other], handled: [])
        XCTAssertEqual(first.machines.map(\.id), ["u1", "default-B"])
        XCTAssertEqual(first.machines[0].limits.maxRPM, 8000, "A typed value stays")
        XCTAssertEqual(first.machines[0].limits.maxHorsepower, 20, "A blank is filled")
        XCTAssertEqual(first.machines[0].spindleTaper, "CAT40")
        XCTAssertEqual(first.machines[0].notes, "Mine")
        XCTAssertEqual(first.handled, ["default-A", "default-B"])

        // A deleted default does not come back.
        let second = MachineDefaults.merge([first.machines[0]], defaults: [spec, other], handled: first.handled)
        XCTAssertEqual(second.machines.map(\.id), ["u1"])
    }

    func testRestoreKeepsIdAndName() {
        let spec = MachineProfile(id: "default-A", name: "Mill A", limits: MachineLimits(maxRPM: 10000), travelX: 30)
        var edited = spec
        edited.name = "My mill"
        edited.limits.maxRPM = 6000
        edited.travelX = 0
        MachineDefaults.restore(&edited, from: spec)
        XCTAssertEqual(edited.name, "My mill")
        XCTAssertEqual(edited.id, "default-A")
        XCTAssertEqual(edited.limits.maxRPM, 10000)
        XCTAssertEqual(edited.travelX, 30)
    }
}
