import XCTest
@testable import MachinistCore

final class MachineFeedTests: XCTestCase {
    /// 1/2 in 3-flute end mill at 1000 SFM, 0.004 per tooth, 0.5 deep, 0.25 wide, 0.3 hp per in³/min.
    private let endMill = MachineCutInput(kind: .endMill, diameter: 0.5, flutes: 3, pitch: 0,
                                          surfaceFeetPerMinute: 1000, chip: 0.004,
                                          depthOfCut: 0.5, widthOfCut: 0.25, unitPower: 0.3)

    private var freeRPM: Double { (1000 * 12 / (Double.pi * 0.5)).rounded() }

    func testNoMachineUsesToolValues() throws {
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: nil))
        XCTAssertEqual(r.rpm, freeRPM, accuracy: 1e-9)
        XCTAssertEqual(r.chip, 0.004, accuracy: 1e-12)
        XCTAssertEqual(r.feedRate, freeRPM * 0.012, accuracy: 1e-9)
        XCTAssertEqual(r.materialRPM, r.rpm)
        XCTAssertTrue(r.limitedBy.isEmpty)
        XCTAssertEqual(try XCTUnwrap(r.horsepower), 0.125 * r.feedRate * 0.3, accuracy: 1e-9)
        XCTAssertNil(r.availableHorsepower)
    }

    func testMaxRPMKeepsChipLoad() throws {
        let machine = MachineProfile(name: "Mill", limits: MachineLimits(maxRPM: 6000))
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: machine))
        XCTAssertEqual(r.rpm, 6000)
        XCTAssertEqual(r.chip, 0.004, accuracy: 1e-12)
        XCTAssertEqual(r.feedRate, 72, accuracy: 1e-9)
        XCTAssertEqual(r.limitedBy, [.maxRPM])
        // The material's own numbers stay as the reference.
        XCTAssertEqual(r.materialRPM, freeRPM, accuracy: 1e-9)
        XCTAssertEqual(r.materialFeedRate, freeRPM * 0.012, accuracy: 1e-9)
        XCTAssertTrue(r.warnings.isEmpty)
    }

    func testMaxFeedCapsFeed() throws {
        let machine = MachineProfile(name: "Mill", limits: MachineLimits(maxRPM: 6000), maxIPM: 50)
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: machine))
        XCTAssertEqual(r.rpm, 6000)
        XCTAssertEqual(r.feedRate, 50, accuracy: 1e-9)
        XCTAssertEqual(r.chip, 50.0 / 18000, accuracy: 1e-12)
        XCTAssertEqual(r.limitedBy, [.maxRPM, .maxIPM])
    }

    func testPowerLowersFeed() throws {
        // 72 in/min × 0.125 in² = 9 in³/min × 0.3 = 2.7 hp. The machine has 2.
        let machine = MachineProfile(name: "Mill", limits: MachineLimits(maxRPM: 6000, maxHorsepower: 2))
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: machine))
        XCTAssertEqual(r.limitedBy, [.maxRPM, .power])
        XCTAssertEqual(try XCTUnwrap(r.horsepower), 2, accuracy: 1e-9)
        XCTAssertEqual(r.feedRate, 72 * 2 / 2.7, accuracy: 1e-9)
        XCTAssertEqual(r.rpm, 6000)
        XCTAssertTrue(r.warnings.isEmpty)
    }

    func testTorqueLowersFeedAtLowRPM() throws {
        // 2 ft-lb at 6000 RPM gives 2.285 hp, under the 20 hp rating: torque is the limit.
        let machine = MachineProfile(name: "Mill", limits: MachineLimits(maxRPM: 6000, maxHorsepower: 20), peakTorque: 2)
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: machine))
        XCTAssertEqual(r.limitedBy, [.maxRPM, .torque])
        let available = 2 * 6000 / 5252.0
        XCTAssertEqual(try XCTUnwrap(r.availableHorsepower), available, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.horsepower), available, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.torque), 2, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.availableTorque), 2, accuracy: 1e-9)
    }

    func testPowerCurve() {
        // Flat 50 ft-lb to 1000 RPM, then constant power, capped at 10 hp.
        let machine = MachineProfile(name: "VMC", limits: MachineLimits(maxHorsepower: 10), peakTorque: 50, peakTorqueRPM: 1000)
        XCTAssertEqual(SpindlePower.availableHorsepower(machine: machine, rpm: 500)!, 50 * 500 / 5252.0, accuracy: 1e-9)
        XCTAssertEqual(SpindlePower.availableHorsepower(machine: machine, rpm: 5000)!, 50 * 1000 / 5252.0, accuracy: 1e-9)
        XCTAssertTrue(SpindlePower.torqueBound(machine: machine, rpm: 500))
        let strong = MachineProfile(name: "VMC", limits: MachineLimits(maxHorsepower: 5), peakTorque: 50)
        XCTAssertEqual(SpindlePower.availableHorsepower(machine: strong, rpm: 5000)!, 5, accuracy: 1e-9)
        XCTAssertFalse(SpindlePower.torqueBound(machine: strong, rpm: 5000))
        XCTAssertNil(SpindlePower.availableHorsepower(machine: MachineProfile(name: "x"), rpm: 1000))
    }

    func testMinRPMRaises() throws {
        let slow = MachineCutInput(kind: .drill, diameter: 1, flutes: 2, pitch: 0, surfaceFeetPerMinute: 50,
                                   chip: 0.008, depthOfCut: 0, widthOfCut: 0, unitPower: 0)
        let machine = MachineProfile(name: "VMC", minRPM: 300)
        let r = try XCTUnwrap(MachineFeedMath.solve(input: slow, machine: machine))
        XCTAssertEqual(r.rpm, 300)
        XCTAssertEqual(r.limitedBy, [.minRPM])
        XCTAssertEqual(r.feedRate, 300 * 0.008, accuracy: 1e-9)
        XCTAssertFalse(r.warnings.isEmpty)
        XCTAssertNil(r.horsepower)
    }

    func testTypedRPMKeptAndFlagged() throws {
        let machine = MachineProfile(name: "Mill", limits: MachineLimits(maxRPM: 6000))
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: machine, manual: MachineCutManual(rpm: 7000)))
        XCTAssertEqual(r.rpm, 7000)
        XCTAssertEqual(r.feedRate, 7000 * 0.012, accuracy: 1e-9)
        XCTAssertTrue(r.limitedBy.isEmpty)
        XCTAssertTrue(r.warnings.contains { $0.contains("over the machine's max") })

        let under = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: machine, manual: MachineCutManual(rpm: 5000)))
        XCTAssertEqual(under.feedRate, 60, accuracy: 1e-9)
        XCTAssertTrue(under.warnings.isEmpty)
    }

    func testTypedFeedSetsChip() throws {
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: nil, manual: MachineCutManual(rpm: 6000, feedRate: 36)))
        XCTAssertEqual(r.feedRate, 36)
        XCTAssertEqual(r.chip, 0.002, accuracy: 1e-12)
        let chip = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: nil, manual: MachineCutManual(rpm: 6000, chip: 0.003)))
        XCTAssertEqual(chip.feedRate, 54, accuracy: 1e-9)
    }

    func testTypedDepthChangesPower() throws {
        let r = try XCTUnwrap(MachineFeedMath.solve(input: endMill, machine: nil, manual: MachineCutManual(rpm: 6000, depthOfCut: 1)))
        XCTAssertEqual(r.depthOfCut, 1)
        XCTAssertEqual(try XCTUnwrap(r.horsepower), 0.25 * 72 * 0.3, accuracy: 1e-9)
    }

    func testTapFollowsPitchAndMaxFeedLowersRPM() throws {
        let tap = MachineCutInput(kind: .tap, diameter: 0.25, flutes: 3, pitch: 0.05, surfaceFeetPerMinute: 30,
                                  chip: 0, depthOfCut: 0, widthOfCut: 0, unitPower: 0.3)
        let free = try XCTUnwrap(MachineFeedMath.solve(input: tap, machine: nil))
        XCTAssertEqual(free.feedRate, free.rpm * 0.05, accuracy: 1e-9)
        XCTAssertNil(free.horsepower)
        let machine = MachineProfile(name: "Mill", maxIPM: 10)
        let r = try XCTUnwrap(MachineFeedMath.solve(input: tap, machine: machine))
        XCTAssertEqual(r.rpm, 200, accuracy: 1e-9)
        XCTAssertEqual(r.feedRate, 10, accuracy: 1e-9)
        XCTAssertEqual(r.limitedBy, [.maxIPM])
    }

    func testNoDiameterGivesNothing() {
        var input = endMill
        input.diameter = 0
        XCTAssertNil(MachineFeedMath.solve(input: input, machine: nil))
    }

    // MARK: Data

    func testOldMachineJSONStillReads() throws {
        let json = #"{"machines":[{"id":"m1","name":"Haas","limits":{"maxRPM":8100,"maxHorsepower":20}}],"setups":[],"selectedMachineID":"m1","current":{"materialID":"al-6061","toolType":"endMill","toolMaterial":"carbide","diameter":0.5,"flutes":3,"operation":"profiling","widthOfCut":0.2,"depthOfCut":0.5,"pitch":0,"aggression":"normal"}}"#
        let bench = FeedsWorkbench.decode(Data(json.utf8))
        XCTAssertEqual(bench.machines.count, 1)
        let machine = try XCTUnwrap(bench.machines.first)
        XCTAssertEqual(machine.name, "Haas")
        XCTAssertEqual(machine.limits.maxRPM, 8100)
        XCTAssertEqual(machine.type, .vmc)
        XCTAssertEqual(machine.maxIPM, 0)
        XCTAssertEqual(machine.spindleTaper, "")
        XCTAssertEqual(bench.selectedMachineID, "m1")
    }

    func testMachineRoundTrip() throws {
        let machine = MachineProfile(name: "VF-2", limits: MachineLimits(maxRPM: 8100, maxHorsepower: 30), type: .vmc,
                                     minRPM: 10, maxIPM: 650, peakTorque: 90, peakTorqueRPM: 2000, spindleTaper: "CAT40",
                                     travelX: 30, travelY: 16, travelZ: 20, notes: "Flood")
        let data = try JSONEncoder().encode(machine)
        XCTAssertEqual(try JSONDecoder().decode(MachineProfile.self, from: data), machine)
    }

    func testBackupCarriesMachinesAndManufacturers() throws {
        let machine = MachineProfile(id: "m1", name: "VF-2", limits: MachineLimits(maxRPM: 8100))
        let snapshot = LibrarySnapshot(machines: [machine], manufacturers: ["OSG", "Harvey"])
        let decoded = try BackupCodec.decode(data: BackupCodec.encodeJSON(snapshot))
        XCTAssertEqual(decoded.machines, [machine])
        XCTAssertEqual(decoded.manufacturers, ["OSG", "Harvey"])

        // An older backup has neither, and merging it leaves both alone.
        let old = try BackupCodec.decode(data: BackupCodec.encodeJSON(LibrarySnapshot()))
        XCTAssertNil(old.machines)
        let kept = LibraryMerge.apply(existing: snapshot, incoming: old, mode: .merge)
        XCTAssertEqual(kept.machines, [machine])
        XCTAssertEqual(kept.manufacturers, ["OSG", "Harvey"])

        let other = MachineProfile(id: "m2", name: "Lathe", type: .lathe)
        let sameName = MachineProfile(id: "m3", name: "vf-2")
        let merged = LibraryMerge.apply(existing: snapshot, incoming: LibrarySnapshot(machines: [machine, sameName, other], manufacturers: ["osg", "Kennametal"]), mode: .merge)
        XCTAssertEqual(merged.machines?.map(\.id), ["m1", "m2"])
        XCTAssertEqual(merged.manufacturers, ["Harvey", "Kennametal", "OSG"])
    }

    func testManufacturerList() {
        XCTAssertEqual(ManufacturerList.normalized([" OSG ", "", "osg", "Harvey", "Kennametal"]), ["Harvey", "Kennametal", "OSG"])
        XCTAssertTrue(ManufacturerList.contains(["OSG"], " osg"))
        XCTAssertFalse(ManufacturerList.contains(["OSG"], "Guhring"))
    }

    func testManufacturerFilter() {
        XCTAssertTrue(ManufacturerFilter.all.matches(""))
        XCTAssertTrue(ManufacturerFilter.named("OSG").matches(" osg "))
        XCTAssertFalse(ManufacturerFilter.named("OSG").matches("OSG Tap"))
        XCTAssertFalse(ManufacturerFilter.named("OSG").matches(""))
        XCTAssertTrue(ManufacturerFilter.unnamed.matches("  "))
        XCTAssertFalse(ManufacturerFilter.unnamed.matches("OSG"))
        XCTAssertEqual(ManufacturerFilter.choices(for: ["OSG", "osg ", "Harvey"]), [.named("Harvey"), .named("OSG")])
        XCTAssertEqual(ManufacturerFilter.choices(for: ["OSG", ""]), [.named("OSG"), .unnamed])
        XCTAssertEqual(ManufacturerFilter.choices(for: ["OSG"], current: .named("Harvey")), [.named("Harvey"), .named("OSG")])
        XCTAssertEqual(ManufacturerFilter.choices(for: []), [])
    }
}
