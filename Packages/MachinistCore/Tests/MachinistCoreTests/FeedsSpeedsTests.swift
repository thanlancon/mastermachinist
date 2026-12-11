import XCTest
@testable import MachinistCore

final class FeedsSpeedsTests: XCTestCase {
    private var al: CutMaterialValues { CutMaterialLibrary.preset(id: "al-6061")! }

    func testLibraryHasEveryGroupAndUniqueIDs() {
        let ids = CutMaterialLibrary.presets.map { $0.0 }
        XCTAssertEqual(Set(ids).count, ids.count)
        let groups = Set(CutMaterialLibrary.presets.map { $0.1.group })
        XCTAssertEqual(groups, Set(CutMaterialLibrary.groups))
        for (_, values) in CutMaterialLibrary.presets {
            XCTAssertGreaterThan(values.millCarbideSFM, 0, values.name)
            XCTAssertGreaterThan(values.millChipAtHalfInch, 0, values.name)
            XCTAssertGreaterThan(values.unitPower, 0, values.name)
        }
    }

    func testEndMillNoThinningAtHalfWidth() throws {
        let setup = CutSetup(materialID: "al-6061", toolType: .endMill, toolMaterial: .carbide,
                             diameter: 0.5, flutes: 3, widthOfCut: 0.25, depthOfCut: 0.5)
        let r = try XCTUnwrap(FeedsSpeedsMath.calculate(setup: setup, material: al))
        XCTAssertEqual(r.rpm, 7639)
        XCTAssertEqual(r.chipThinningFactor, 1, accuracy: 1e-12)
        XCTAssertEqual(r.chipLoad, 0.004, accuracy: 1e-12)
        XCTAssertEqual(r.feedRate, 0.012 * 7639, accuracy: 1e-9)
        XCTAssertEqual(r.removalRate, 0.25 * 0.5 * 0.012 * 7639, accuracy: 1e-9)
        XCTAssertEqual(r.horsepower, r.removalRate * 0.30, accuracy: 1e-9)
        XCTAssertTrue(r.warnings.isEmpty)
    }

    func testChipThinning() {
        XCTAssertEqual(FeedsSpeedsMath.chipThinningFactor(diameter: 0.5, widthOfCut: 0.05), 0.5 / 0.3, accuracy: 1e-12)
        XCTAssertEqual(FeedsSpeedsMath.chipThinningFactor(diameter: 0.5, widthOfCut: 0.5), 1)
        XCTAssertEqual(FeedsSpeedsMath.chipThinningFactor(diameter: 0.5, widthOfCut: 0.00001), 5)
    }

    func testBallEffectiveDiameter() {
        XCTAssertEqual(FeedsSpeedsMath.ballEffectiveDiameter(diameter: 0.5, depth: 0.1), 0.4, accuracy: 1e-12)
        XCTAssertEqual(FeedsSpeedsMath.ballEffectiveDiameter(diameter: 0.5, depth: 0.3), 0.5)
    }

    func testSizeFactor() {
        XCTAssertEqual(FeedsSpeedsMath.sizeFactor(diameter: 0.25), 0.5, accuracy: 1e-12)
        XCTAssertEqual(FeedsSpeedsMath.sizeFactor(diameter: 0.5), 1, accuracy: 1e-12)
        XCTAssertEqual(FeedsSpeedsMath.sizeFactor(diameter: 1.0), pow(2, 0.75), accuracy: 1e-12)
    }

    func testMachineClampKeepsChipLoad() throws {
        let setup = CutSetup(materialID: "al-6061", diameter: 0.5, flutes: 3, widthOfCut: 0.25, depthOfCut: 0.5)
        let r = try XCTUnwrap(FeedsSpeedsMath.calculate(setup: setup, material: al, machine: MachineLimits(maxRPM: 6000, maxHorsepower: 2)))
        XCTAssertEqual(r.rpm, 6000)
        XCTAssertTrue(r.rpmClamped)
        XCTAssertEqual(r.feedRate, 72, accuracy: 1e-9)
        XCTAssertLessThan(r.actualSFM, r.targetSFM)
        XCTAssertTrue(r.warnings.contains { $0.contains("power") })
    }

    func testAggressionScalesSpeedAndChip() throws {
        var setup = CutSetup(materialID: "al-6061", diameter: 0.5, flutes: 3, widthOfCut: 0.25, depthOfCut: 0.5)
        setup.aggression = .conservative
        let r = try XCTUnwrap(FeedsSpeedsMath.calculate(setup: setup, material: al))
        XCTAssertEqual(r.targetSFM, 800, accuracy: 1e-9)
        XCTAssertEqual(r.chipLoad, 0.0032, accuracy: 1e-12)
    }

    func testDrillTapTurning() throws {
        let steel = try XCTUnwrap(CutMaterialLibrary.preset(id: "st-1018"))
        let drill = try XCTUnwrap(FeedsSpeedsMath.calculate(
            setup: CutSetup(toolType: .drill, toolMaterial: .hss, diameter: 0.5), material: steel))
        XCTAssertEqual(drill.rpm, 611) // 80·12/(π·0.5) = 611.15
        XCTAssertEqual(drill.feedPerRev, 0.006, accuracy: 1e-12)

        let tap = try XCTUnwrap(FeedsSpeedsMath.calculate(
            setup: CutSetup(toolType: .tap, toolMaterial: .hss, diameter: 0.25, pitch: 1.0 / 20, aggression: .aggressive), material: steel))
        XCTAssertEqual(tap.targetSFM, 35, accuracy: 1e-12) // tap ignores aggression
        XCTAssertEqual(tap.feedRate, Double(tap.rpm) / 20, accuracy: 1e-9)

        let turn = try XCTUnwrap(FeedsSpeedsMath.calculate(
            setup: CutSetup(toolType: .turning, toolMaterial: .carbide, diameter: 2, depthOfCut: 0.05), material: steel))
        XCTAssertEqual(turn.rpm, 1146) // 600·12/(π·2)
        XCTAssertEqual(turn.removalRate, 12 * turn.actualSFM * 0.010 * 0.05, accuracy: 1e-9)
    }

    func testNoHSSSpeedWarns() throws {
        let hard = try XCTUnwrap(CutMaterialLibrary.preset(id: "st-hard"))
        let r = try XCTUnwrap(FeedsSpeedsMath.calculate(setup: CutSetup(toolMaterial: .hss), material: hard))
        XCTAssertEqual(r.rpm, 0)
        XCTAssertFalse(r.warnings.isEmpty)
    }

    func testEditAndRestorePerMaterial() throws {
        var book = CutMaterialBook()
        var values = al
        values.millCarbideSFM = 1200
        values.notes = "mine"
        book.set(values, for: "al-6061")
        XCTAssertTrue(try XCTUnwrap(book.material(id: "al-6061")).isModified)
        XCTAssertEqual(try XCTUnwrap(book.material(id: "al-6061")).values.changedFields(from: al), ["millCarbideSFM", "notes"])
        XCTAssertFalse(try XCTUnwrap(book.material(id: "al-7075")).isModified)

        book.restore(field: .millCarbideSFM, id: "al-6061")
        XCTAssertEqual(try XCTUnwrap(book.material(id: "al-6061")).values.millCarbideSFM, 1000)
        XCTAssertTrue(try XCTUnwrap(book.material(id: "al-6061")).isModified) // notes still changed

        book.restore(id: "al-6061")
        XCTAssertNil(book.overrides["al-6061"])
        XCTAssertFalse(try XCTUnwrap(book.material(id: "al-6061")).isModified)

        // Setting the defaults back by hand also clears the override.
        book.set(values, for: "al-6061")
        book.set(al, for: "al-6061")
        XCTAssertTrue(book.overrides.isEmpty)
    }

    func testCustomMaterialRestoresToHowItWasMade() throws {
        var book = CutMaterialBook()
        let id = book.addCustom(from: al, name: "My 6063")
        var values = try XCTUnwrap(book.material(id: id)).values
        XCTAssertEqual(values.group, "Custom")
        values.millCarbideSFM = 50
        book.set(values, for: id)
        XCTAssertTrue(try XCTUnwrap(book.material(id: id)).isModified)
        book.restoreAll()
        XCTAssertEqual(try XCTUnwrap(book.material(id: id)).values.millCarbideSFM, 1000)

        let decoded = CutMaterialBook.decode(book.encoded())
        XCTAssertEqual(decoded, book)
        book.deleteCustom(id: id)
        XCTAssertNil(book.material(id: id))
    }

    func testWorkbenchRoundTrip() {
        let machine = MachineProfile(name: "Haas VF-2", limits: MachineLimits(maxRPM: 8100, maxHorsepower: 30))
        let saved = SavedCutSetup(name: "Pocket", machineID: machine.id, setup: CutSetup())
        let bench = FeedsWorkbench(machines: [machine], setups: [saved], selectedMachineID: machine.id)
        let decoded = FeedsWorkbench.decode(bench.encoded())
        XCTAssertEqual(decoded, bench)
        XCTAssertEqual(decoded.limits.maxRPM, 8100)
        XCTAssertEqual(decoded.setups(for: machine.id).count, 1)
        XCTAssertEqual(FeedsWorkbench.decode(Data("junk".utf8)), FeedsWorkbench())
    }
}
