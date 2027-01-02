import XCTest
@testable import MachinistCore

final class DataTransferTests: XCTestCase {
    private let now = "2027-01-01T00:00:00Z"
    private let codeMachines = [
        CodeMachine(id: "MakinoF5", name: "Makino F5", details: "", kinds: [.gCode, .mCode]),
        CodeMachine(id: "TRL16", name: "TRL16", details: "", kinds: [.gCode, .mCode]),
    ]

    private func state() -> TransferState {
        let mill = MachineProfile(id: "m1", name: "Sample mill", limits: MachineLimits(maxRPM: 10000, maxHorsepower: 15), travelX: 30, notes: "Line 1\nLine, 2")
        let endMill = ToolSnapshot(
            id: UUID(), type: .bullNose, name: "Half, \"bull\"", toolNumber: "1", maker: "OSG", notes: "two\nlines", isFavorite: true,
            diameterInches: 0.5, fluteCount: 4, specs: ToolSpecs(numbers: ["cornerRadius": 0.03]), createdAt: now, updatedAt: now,
            materials: [
                MaterialSnapshot(id: UUID(), name: "6061", group: "Aluminum", surfaceFeetPerMinute: 900, chipInches: 0.004, notes: "Air",
                                 depthOfCutInches: 0.5, widthOfCutInches: 1.0 / 3, operation: "profile", machineID: "m1"),
                MaterialSnapshot(id: UUID(), name: "6061", group: "Aluminum", surfaceFeetPerMinute: 700, chipInches: 0.003, sortIndex: 1, operation: "slot"),
            ])
        let tap = ToolSnapshot(id: UUID(), kind: .tap, name: "Quarter", toolNumber: "21", toolMaterial: .hss, threadSize: "1/4-20", threadSeries: .unc,
                               majorDiameterInches: 0.25, pitchInches: 0.05, createdAt: now, updatedAt: now,
                               materials: [MaterialSnapshot(id: UUID(), name: "1018", surfaceFeetPerMinute: 30, threadPercent: 70)])
        let drill = ToolSnapshot(id: UUID(), kind: .drill, name: "#7", diameterInches: 0.201, pointAngleDegrees: 135, createdAt: now, updatedAt: now)
        var book = CutMaterialBook()
        let preset = CutMaterialLibrary.presets[0]
        var edited = preset.1
        edited.millCarbideSFM += 25
        book.set(edited, for: preset.0)
        book.addCustom(from: preset.1, name: "My alloy")
        let codes = CodeFileSnapshot(machine: "MakinoF5", kind: .gCode, csv: "Code,Name,Notes\nG0,Rapid,\nG1,Linear,\"a, b\"\n")!
        return TransferState(tools: [endMill, tap, drill], book: book, machines: [mill], manufacturers: ["Kennametal", "OSG"], codes: [codes],
                             nxShortcuts: [NXShortcut(group: "File", keys: "Ctrl+S", command: "Save"), NXShortcut(group: "View", keys: "F8", command: "Snap view", notes: "n")])
    }

    private func allPicks(_ s: TransferState) -> [DataCategory: Set<String>] {
        let categories: [DataCategory] = [.tools, .materials, .machines, .manufacturers, .codes("MakinoF5"), .nxShortcuts]
        return Dictionary(uniqueKeysWithValues: categories.map { ($0, Set(DataExport.items($0, in: s).map(\.id))) })
    }

    private func read(_ data: Data) -> ReadResult { TransferReader.read(PickedFile(name: "a.json", data: data), machines: codeMachines) }
    private func read(_ text: String) -> ReadResult { read(Data(text.utf8)) }
    private func json(_ parts: String) -> String { #"{"format":"mastermachinist.library","version":5,\#(parts)}"# }

    private func importAll(_ incoming: LibrarySnapshot, into s: TransferState, _ edit: (inout ImportDecisions) -> Void = { _ in }) -> (state: TransferState, results: [ImportCategoryResult]) {
        let plans = DataImport.plan(incoming, state: s)
        var decisions = DataImport.startingDecisions(plans)
        edit(&decisions)
        return DataImport.apply(incoming, to: s, plans: plans, decisions: decisions)
    }

    private func assertAllSame(_ incoming: LibrarySnapshot, _ s: TransferState, categories: Int = 6, line: UInt = #line) {
        let plans = DataImport.plan(incoming, state: s)
        XCTAssertEqual(plans.count, categories, line: line)
        for plan in plans {
            for item in plan.items where item.status != .same { XCTFail("\(plan.id) \(item.item.title): \(item.mine) / \(item.file)", line: line) }
            XCTAssertTrue(plan.missing.isEmpty, line: line)
        }
        XCTAssertTrue(DataImport.startingDecisions(plans).included.isEmpty, line: line)
    }

    func testJSONHoldsEveryCategoryAndReadsBackTheSame() throws {
        let s = state()
        let data = try BackupCodec.encodeJSON(DataExport.snapshot(s, picks: allPicks(s), exportedAt: now))
        let result = read(data)
        XCTAssertNil(result.problem)
        XCTAssertEqual(result.detail, "Exported 2027-01-01 · 6 categories")
        assertAllSame(result.incoming, s)

        // A new phone gets everything, links and ids included.
        let fresh = importAll(result.incoming, into: TransferState()).state
        XCTAssertEqual(fresh.tools, s.tools)
        XCTAssertEqual(fresh.machines, s.machines)
        XCTAssertEqual(fresh.materialList, s.materialList)
        XCTAssertEqual(fresh.book.overrides, s.book.overrides)
        XCTAssertEqual(fresh.manufacturers, s.manufacturers)
        XCTAssertEqual(fresh.codes, s.codes)
        XCTAssertEqual(fresh.nxShortcuts, s.nxShortcuts)
    }

    func testExportHoldsOnlyThePickedItems() throws {
        let s = state()
        let snapshot = DataExport.snapshot(s, picks: [.tools: [s.tools[2].id.uuidString], .nxShortcuts: []], exportedAt: now)
        XCTAssertEqual(snapshot.tools.map(\.name), ["#7"])
        XCTAssertNil(snapshot.materialList)
        XCTAssertNil(snapshot.machines)
        XCTAssertNil(snapshot.codes)
        XCTAssertNil(snapshot.nxShortcuts)
    }

    /// Keep mine, Use the file, Keep both, and items turned off.
    func testChoicesForADifferentTool() throws {
        let s = state()
        var file = DataExport.snapshot(s, picks: [.tools: Set(s.tools.map(\.id.uuidString))], exportedAt: now)
        file.tools[0].toolNumber = "9"
        file.tools.append(ToolSnapshot(id: UUID(), name: "New one", diameterInches: 0.25, fluteCount: 2))
        let plan = try XCTUnwrap(DataImport.plan(file, state: s).first)
        XCTAssertEqual([plan.count(.new), plan.count(.different), plan.count(.same)], [1, 1, 2])
        let different = try XCTUnwrap(plan.items.first { $0.status == .different })
        XCTAssertEqual(different.mine, "T number 1")
        XCTAssertEqual(different.file, "T number 9")

        let used = importAll(file, into: s)
        XCTAssertEqual(used.state.tools.map(\.toolNumber), ["9", "21", "", ""])
        XCTAssertEqual(used.results, [ImportCategoryResult(category: .tools, added: 1, replaced: 1, same: 2)])

        let kept = importAll(file, into: s) { $0.choice = .keepMine }
        XCTAssertEqual(kept.state.tools[0], s.tools[0])
        XCTAssertEqual(kept.results[0].changes, 1)

        let both = importAll(file, into: s) { $0.choices[.tools] = [different.id: .keepBoth] }
        XCTAssertEqual(both.state.tools.count, 5)
        XCTAssertEqual(Set(both.state.tools.map(\.id)).count, 5)
        XCTAssertEqual(both.state.tools[0], s.tools[0])
        XCTAssertTrue(both.state.tools.contains { $0.name == "Half, \"bull\" (from file)" && $0.toolNumber == "9" })

        let off = importAll(file, into: s) { $0.off[.tools] = Set(plan.items.map(\.id)) }
        XCTAssertEqual(off.state, s)
        let none = importAll(file, into: s) { $0.included = [] }
        XCTAssertEqual(none.state, s)
        XCTAssertEqual(none.results[0].included, false)
    }

    func testRemoveMissingOnlyTouchesPickedCategories() throws {
        let s = state()
        var file = DataExport.snapshot(s, picks: allPicks(s), exportedAt: now)
        file.tools.removeLast()
        file.nxShortcuts?.removeLast()
        file.materialList = [CutMaterialEntry(id: s.materialList[1].id, values: s.materialList[1].values)]
        let result = importAll(file, into: s) { $0.removeMissing = true; $0.included = [.tools, .materials] }
        XCTAssertEqual(result.state.tools, Array(s.tools.dropLast()))
        XCTAssertEqual(result.state.nxShortcuts, s.nxShortcuts, "NX Shortcuts was not picked")
        // Built-in materials cannot be removed; the custom one can.
        XCTAssertEqual(result.state.materialList.count, s.materialList.count - 1)
        XCTAssertEqual(result.state.book.overrides, s.book.overrides)
        // Off by default.
        XCTAssertEqual(importAll(file, into: s).state, s)
    }

    /// The same machine and material under other ids on this phone: nothing is added twice, and the links follow.
    func testLinksFollowNamesAcrossPhones() throws {
        let s = state()
        var other = s
        other.machines[0].id = "other"
        other.tools = []
        let file = DataExport.snapshot(s, picks: [.tools: [s.tools[0].id.uuidString], .machines: ["m1"]], exportedAt: now)
        let data = try BackupCodec.encodeJSON(file)
        let incoming = read(data).incoming
        let result = importAll(incoming, into: other).state
        XCTAssertEqual(result.machines, other.machines)
        XCTAssertEqual(result.tools[0].materials[0].machineID, "other")
        // The tool alone, without its machine in the file, finds the machine by name.
        let alone = try BackupCodec.encodeJSON(DataExport.snapshot(s, picks: [.tools: [s.tools[0].id.uuidString]], exportedAt: now))
        let second = read(alone).incoming
        XCTAssertEqual(importAll(second, into: other).state.tools[0].materials[0].machineID, "other")
    }

    func testBadFilesSayWhatIsWrong() {
        XCTAssertEqual(read("").problem, "The file is empty.")
        // CSV is not read, whatever it holds.
        for text in ["Type,Name\nendMill,A\n", "Keys,Command\nF9,Do it\n", "# MasterMachinist CSV version 4.\nrecord_type,id\n"] {
            XCTAssertEqual(read(text).problem, "This is not a JSON file. Use a file exported from this app.")
        }
        XCTAssertEqual(read("{\"format\":\"other\"}").problem?.contains("not a MasterMachinist backup"), true)
        XCTAssertEqual(read("{\"format\":\"mastermachinist.library\",\"version\":99}").problem?.contains("Update the app"), true)
        XCTAssertEqual(read("{\"format\":").problem?.contains("could not be read"), true)
        let codes = read(json(#""tools":[],"manufacturers":["OSG"],"codes":[{"machine":"MakinoF5","file":"GCodes","rows":[{"Name":"Rapid"}]}]"#))
        XCTAssertEqual(codes.problem, "GCodes has no Code column.")
        XCTAssertNil(codes.incoming.manufacturers, "A file with a problem brings nothing in")
    }

    func testACodeListReplacesTheOneHere() throws {
        let s = state()
        let result = read(json(#""tools":[],"codes":[{"machine":"MakinoF5","file":"GCodes","rows":[{"Code":"G0","Name":"Rapid"},{"Code":"G2","Name":"Arc, clockwise"}]},{"machine":"Gone","file":"GCodes","rows":[{"Code":"G0","Name":"Rapid"}]}]"#))
        XCTAssertEqual(result.warnings.count, 1)
        let plans = DataImport.plan(result.incoming, state: s)
        XCTAssertEqual(plans.map(\.category), [.codes("MakinoF5")])
        XCTAssertEqual(plans[0].items[0].file, "2 codes, 1 new or changed")
        let after = importAll(result.incoming, into: s).state.codes[0]
        // The list is kept on the phone as a table, and reads back with its commas.
        XCTAssertEqual(try CodeReference.entries(kind: .gCode, csv: after.csv).map(\.name), ["Rapid", "Arc, clockwise"])
    }

    func testOlderBackupsStillRead() throws {
        let s = state()
        let old = LibrarySnapshot(tools: s.tools, machines: s.machines, manufacturers: s.manufacturers)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: try BackupCodec.encodeJSON(old)) as? [String: Any])
        object["version"] = 4
        let data = try JSONSerialization.data(withJSONObject: object)
        assertAllSame(read(data).incoming, s, categories: 3)
    }

    /// The sample JSON Kevin was sent: flat machine limits, sizes as text, and no ids on materials or shortcuts.
    func testHandMadeJSONReads() {
        let text = """
        {"format":"mastermachinist.library","version":5,
         "tools":[{"id":"11111111-0000-4000-8000-000000000004","kind":"bullNose","name":"Bull","diameterInches":0.375,"fluteCount":3,"specs":"cornerRadius=0.03",
                   "materials":[{"name":"Sample steel","operation":"finish","machine":"Sample lathe","surfaceFeetPerMinute":400}]}],
         "materials":[{"id":"sample-steel","name":"Sample steel","group":"Steel","millCarbideSFM":350}],
         "machines":[{"id":"sample-lathe","name":"Sample lathe","type":"Lathe","maxRPM":4000,"horsepower":15}],
         "manufacturers":["Sample Tool Co"],
         "codes":[{"machine":"MakinoF5","file":"GCodes","rows":[{"Name":"Sample","Code":"G900"}]}],
         "nxShortcuts":[{"keys":"F12","command":"Another"}]}
        """
        let empty = TransferState()
        let result = read(text)
        XCTAssertNil(result.problem)
        let fresh = importAll(result.incoming, into: empty).state
        XCTAssertEqual(fresh.tools[0].specs.number(.cornerRadius), 0.03)
        XCTAssertEqual(fresh.tools[0].materials[0].machineID, "sample-lathe")
        XCTAssertEqual(fresh.machines[0].limits, MachineLimits(maxRPM: 4000, maxHorsepower: 15))
        XCTAssertEqual(fresh.machines[0].type, .lathe)
        XCTAssertEqual(fresh.book.customs.first?.id, "sample-steel")
        XCTAssertEqual(fresh.codes[0].columns, ["Code", "Name"])
        XCTAssertEqual(fresh.nxShortcuts.count, 1)
    }

    func testShortcutsMatchWithoutIDs() throws {
        let s = state()
        let result = read(json(#""tools":[],"nxShortcuts":[{"group":"File","keys":"Ctrl+S","command":"Save"},{"group":"View","keys":"F9","command":"Snap view","notes":"n"}]"#))
        let plan = try XCTUnwrap(DataImport.plan(result.incoming, state: s).first)
        XCTAssertEqual(plan.items.map(\.status), [.same, .different])
        XCTAssertEqual(plan.items[1].file, "Keys F9")
        let after = importAll(result.incoming, into: s).state
        XCTAssertEqual(after.nxShortcuts.map(\.id), s.nxShortcuts.map(\.id))
        XCTAssertEqual(after.nxShortcuts[1].keys, "F9")
    }

    func testUndoStateSavesAndLoads() throws {
        let s = state()
        XCTAssertEqual(try JSONDecoder().decode(TransferState.self, from: JSONEncoder().encode(s)), s)
    }
}
