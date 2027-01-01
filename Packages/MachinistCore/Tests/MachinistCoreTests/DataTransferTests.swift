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

    private func read(_ files: [(String, String)], _ s: TransferState) -> ReadResult {
        TransferReader.read(files.map { PickedFile(name: $0.0, data: Data($0.1.utf8)) }, state: s, machines: codeMachines, now: now)
    }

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
        let result = TransferReader.read([PickedFile(name: "a.json", data: data)], state: s, machines: codeMachines, now: now)
        XCTAssertEqual(result.files.first?.state, .ready)
        XCTAssertEqual(result.files.first?.detail, "Exported 2027-01-01 · 6 categories")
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

    func testCSVFilesReadBackTheSame() throws {
        let s = state()
        let files = DataExport.csvFiles(DataExport.snapshot(s, picks: allPicks(s), exportedAt: now))
        XCTAssertEqual(files.map(\.name), ["MyTools.csv", "Materials.csv", "Machines.csv", "Manufacturers.csv", "MakinoF5_GCodes.csv", "NXShortcuts.csv"])
        let result = read(files.map { ($0.name, $0.text) }, s)
        XCTAssertEqual(result.files.map(\.state), Array(repeating: .ready, count: 6))
        XCTAssertEqual(result.warnings, [])
        assertAllSame(result.incoming, s)

        // On an empty phone the tools still link to the machine that comes in with them, whichever file is first.
        let empty = TransferState()
        let fresh = importAll(read(files.map { ($0.name, $0.text) }, empty).incoming, into: empty).state
        let tool = try XCTUnwrap(fresh.tools.first { $0.id == s.tools[0].id })
        XCTAssertEqual(tool.materials.map(\.machineID), ["m1", ""])
        XCTAssertEqual(tool.materials.map(\.operation), ["profile", "slot"])
        XCTAssertEqual(tool.specs, s.tools[0].specs)
        XCTAssertEqual(tool.notes, "two\nlines")
        let tap = try XCTUnwrap(fresh.tools.first { $0.id == s.tools[1].id })
        XCTAssertEqual(tap.threadSeries, .unc)
        XCTAssertEqual(tap.threadSize, "1/4-20")
        XCTAssertEqual(tap.materials[0].threadPercent, 70)
        XCTAssertEqual(fresh.machines, s.machines)
        XCTAssertEqual(fresh.materialList.count, s.materialList.count)
    }

    func testExportHoldsOnlyThePickedItems() throws {
        let s = state()
        let snapshot = DataExport.snapshot(s, picks: [.tools: [s.tools[2].id.uuidString], .nxShortcuts: []], exportedAt: now)
        XCTAssertEqual(snapshot.tools.map(\.name), ["#7"])
        XCTAssertNil(snapshot.materialList)
        XCTAssertNil(snapshot.machines)
        XCTAssertNil(snapshot.codes)
        XCTAssertNil(snapshot.nxShortcuts)
        XCTAssertEqual(DataExport.csvFiles(snapshot).map(\.name), ["MyTools.csv"])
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
        let incoming = TransferReader.read([PickedFile(name: "a.json", data: data)], state: other, machines: codeMachines, now: now).incoming
        let result = importAll(incoming, into: other).state
        XCTAssertEqual(result.machines, other.machines)
        XCTAssertEqual(result.tools[0].materials[0].machineID, "other")
        // The tool alone, without its machine in the file, finds the machine by name.
        let alone = try BackupCodec.encodeJSON(DataExport.snapshot(s, picks: [.tools: [s.tools[0].id.uuidString]], exportedAt: now))
        let second = TransferReader.read([PickedFile(name: "a.json", data: alone)], state: other, machines: codeMachines, now: now).incoming
        XCTAssertEqual(importAll(second, into: other).state.tools[0].materials[0].machineID, "other")
    }

    func testToolRowsTypedInExcel() throws {
        let s = state()
        let csv = """
        Type,Name,T number,Diameter in,Flutes,Thread,Material,Operation,Machine,Surface speed sfm
        End mill,New EM,7,0.375,3,,6061,Facing,sample mill,"1,200"
        End mill,New EM,7,0.375,3,,1018,,Nobody's mill,300
        tap,M8 tap,8,,,M8 × 1.25,,,,
        drill,#7,,0.201,,,,,,
        """
        let result = read([("MyTools.csv", csv)], s)
        XCTAssertEqual(result.files[0].state, .ready)
        XCTAssertEqual(result.warnings.count, 1)
        XCTAssertTrue(result.warnings[0].contains("Nobody's mill"))
        let tools = result.incoming.tools
        XCTAssertEqual(tools.map(\.name), ["New EM", "M8 tap", "#7"])
        XCTAssertEqual(tools[0].materials.map(\.surfaceFeetPerMinute), [1200, 300])
        XCTAssertEqual(tools[0].materials.map(\.machineID), ["m1", ""])
        XCTAssertEqual(tools[0].materials[0].operation, "facing")
        XCTAssertEqual(tools[1].threadSeries, .metricCoarse)
        XCTAssertEqual(tools[1].pitchInches, 1.25 / 25.4, accuracy: 1e-9)
        XCTAssertEqual(tools[1].majorDiameterInches, 8 / 25.4, accuracy: 1e-9)
        // No Tool ID: the drill already here is found by type, name, and T number. Columns the sheet lacks keep their values.
        XCTAssertEqual(tools[2].id, s.tools[2].id)
        XCTAssertEqual(tools[2].pointAngleDegrees, 135)
        // Importing the same sheet twice adds nothing the second time.
        let once = importAll(result.incoming, into: s).state
        let again = DataImport.plan(read([("MyTools.csv", csv)], once).incoming, state: once)
        XCTAssertEqual(again[0].count(.same), 3, "\(again[0].items.map { [$0.item.title, $0.mine, $0.file] })")
    }

    func testBadFilesSayWhatIsWrong() {
        let s = state()
        func failure(_ name: String, _ text: String) -> String {
            if case .failed(let message) = read([(name, text)], s).files[0].state { return message }
            return "no failure"
        }
        XCTAssertEqual(failure("a.csv", ""), "The file is empty.")
        XCTAssertTrue(failure("a.csv", "Foo,Bar\n1,2\n").contains("does not know these columns"))
        XCTAssertTrue(failure("MyTools.csv", "Type,Name,Diameter in\nendMill,A,\"0,5\"\n").hasPrefix("Row 2: Diameter in"))
        XCTAssertTrue(failure("MyTools.csv", "Type,Name\nendMill,A\nlaser,B\n").hasPrefix("Row 3: The app has no tool type"))
        XCTAssertTrue(failure("MyTools.csv", "Type,Name,Material,Operation\nendMill,A,6061,Facng\n").contains("no operation \"Facng\""))
        XCTAssertTrue(failure("Machines.csv", "Name,Max RPM\nX,-5\n").contains("Max RPM"))
        XCTAssertTrue(failure("MyTools.csv", "Type,Name\n").contains("no rows"))
        XCTAssertTrue(failure("a.json", "{\"format\":\"other\"}").contains("not a MasterMachinist backup"))
        XCTAssertTrue(failure("a.json", "{\"format\":\"mastermachinist.library\",\"version\":99}").contains("Update the app"))
        // One bad file does not stop the others.
        let mixed = read([("bad.csv", "Foo\n1\n"), ("NXShortcuts.csv", "Keys,Command\nF9,Do it\n")], s)
        XCTAssertEqual(mixed.incoming.nxShortcuts?.count, 1)
        XCTAssertEqual(mixed.files[1].state, .ready)
    }

    func testAFileForOneCategory() throws {
        let s = state()
        func one(_ name: String, _ text: String, _ category: DataCategory?) -> ReadResult {
            TransferReader.read([PickedFile(name: name, data: Data(text.utf8), category: category)], state: s, machines: codeMachines, now: now)
        }
        func failure(_ result: ReadResult) -> String { if case .failed(let message) = result.files[0].state { return message } else { return "no failure" } }
        let machines = "Name,Type,Max RPM\nNew mill,VMC,9000\n", codes = "Code,Name\nG0,Rapid\n", keys = "Keys,Command\nF9,Do it\n"
        XCTAssertEqual(failure(one("Machines.csv", machines, .nxShortcuts)), "Machines.csv is a Machines file, not NX Shortcuts.")
        XCTAssertEqual(failure(one("NX.csv", keys, .codes("TRL16"))), "NX.csv is an NX Shortcuts file, not TRL16 codes.")
        XCTAssertEqual(failure(one("GCodes.csv", codes, .tools)), "GCodes.csv is a G codes file, not My Tools.")
        XCTAssertEqual(failure(one("MakinoF5_GCodes.csv", codes, .codes("TRL16"))), "MakinoF5_GCodes.csv is a Makino F5 codes file, not TRL16 codes.")
        XCTAssertEqual(failure(one("Variables.csv", "Variable,Name\n#1,A\n", .codes("TRL16"))), "Variables.csv has Variables, and TRL16 has no list for them.")
        XCTAssertEqual(one("Machines.csv", machines, .machines).incoming.machines?.count, 1)
        XCTAssertEqual(one("Short.csv", "Name,Type\nNew lathe,Lathe\n", .machines).incoming.machines?.first?.type, .lathe)
        XCTAssertEqual(one("Any.csv", keys, nil).files[0].category, .nxShortcuts)

        // The row says the machine, so only an unknown list is asked for.
        let plain = one("GCodes.csv", codes, .codes("TRL16")).files[0]
        XCTAssertEqual(plain.target, CodeTarget(machine: "TRL16", kind: .gCode))
        XCTAssertTrue(plain.choices.isEmpty)
        XCTAssertEqual(one("stuff.csv", codes, .codes("TRL16")).files[0].state,
                       .needsTarget([CodeTarget(machine: "TRL16", kind: .gCode), CodeTarget(machine: "TRL16", kind: .mCode)]))
    }

    func testABackupForOneCategoryAndAFileInPlaceOfItsPart() throws {
        let s = state()
        let json = try BackupCodec.encodeJSON(DataExport.snapshot(s, picks: allPicks(s), exportedAt: now))
        func plans(_ files: [PickedFile]) -> [ImportCategoryPlan] {
            DataImport.plan(TransferReader.read(files, state: s, machines: codeMachines, now: now).incoming, state: s)
        }
        for category in [DataCategory.tools, .materials, .machines, .manufacturers, .codes("MakinoF5"), .nxShortcuts] {
            XCTAssertEqual(plans([PickedFile(name: "a.json", data: json, category: category)]).map(\.category), [category])
        }
        let none = TransferReader.read([PickedFile(name: "a.json", data: json, category: .codes("TRL16"))], state: s, machines: codeMachines, now: now)
        XCTAssertEqual(none.files[0].state, .failed("a.json has no TRL16 codes in it."))

        let sheet = PickedFile(name: "Machines.csv", data: Data("Name,Max RPM\nOther mill,9000\n".utf8), category: .machines)
        for files in [[PickedFile(name: "a.json", data: json), sheet], [sheet, PickedFile(name: "a.json", data: json)]] {
            let mixed = plans(files)
            XCTAssertEqual(mixed.count, 6)
            XCTAssertEqual(mixed.first { $0.category == .machines }?.items.map(\.item.title), ["Other mill"], "The sheet replaces the backup's machines")
        }
        XCTAssertEqual(TransferReader.read([PickedFile(name: "a.json", data: json), sheet], state: s, machines: codeMachines, now: now).files[0].detail,
                       "Exported 2027-01-01 · 6 categories")
    }

    func testCodeFilesAskForTheMachineOnlyWhenNeeded() throws {
        let s = state()
        let csv = "Code,Name\nG0,Rapid\nG2,Arc\n"
        XCTAssertEqual(read([("MakinoF5_GCodes 2.csv", csv)], s).files[0].target, CodeTarget(machine: "MakinoF5", kind: .gCode))
        let plain = read([("GCodes.csv", csv)], s)
        XCTAssertEqual(plain.files[0].state, .needsTarget([CodeTarget(machine: "MakinoF5", kind: .gCode), CodeTarget(machine: "TRL16", kind: .gCode)]))
        XCTAssertEqual(plain.incoming.codes, [])
        if case .needsTarget(let choices) = read([("stuff.csv", csv)], s).files[0].state { XCTAssertEqual(choices.count, 4) } else { XCTFail("Not asked") }

        let picked = TransferReader.read([PickedFile(name: "GCodes.csv", data: Data(csv.utf8), target: CodeTarget(machine: "MakinoF5", kind: .gCode))],
                                         state: s, machines: codeMachines, now: now)
        XCTAssertEqual(picked.files[0].choices.count, 2, "A picked machine can be changed")
        let plans = DataImport.plan(picked.incoming, state: s)
        XCTAssertEqual(plans[0].category, .codes("MakinoF5"))
        XCTAssertEqual(plans[0].items[0].file, "2 codes, 1 new or changed")
        let result = importAll(picked.incoming, into: s).state
        XCTAssertEqual(result.codes[0].rows.map(\.[0]), ["G0", "G2"])
    }

    func testOlderBackupsStillRead() throws {
        let s = state()
        let old = LibrarySnapshot(tools: s.tools, machines: s.machines, manufacturers: s.manufacturers)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: try BackupCodec.encodeJSON(old)) as? [String: Any])
        object["version"] = 4
        let data = try JSONSerialization.data(withJSONObject: object)
        let json = TransferReader.read([PickedFile(name: "MasterMachinist-backup.json", data: data)], state: s, machines: codeMachines, now: now)
        assertAllSame(json.incoming, s, categories: 3)
        assertAllSame(read([("MasterMachinist-library.csv", BackupCodec.encodeCSV(old))], s).incoming, s, categories: 1)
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
        let result = read([("sample.json", text)], empty)
        XCTAssertEqual(result.files[0].state, .ready)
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
        let result = read([("NXShortcuts.csv", "Group,Keys,Command,Notes\nFile,Ctrl+S,Save,\nView,F9,Snap view,n\n")], s)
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
