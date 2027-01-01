import XCTest
import SwiftData
import MachinistCore
@testable import MasterMachinist

/// An import saves to the tool library, the lists, and the code files; Undo puts all of them back, also after a relaunch.
@MainActor
final class TransferStoreTests: XCTestCase {
    func testImportThenUndoAfterRelaunch() throws {
        let schema = Schema(versionedSchema: MasterMachinistSchema.Current.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let feeds = FeedsStore.shared, shortcuts = NXShortcutStore.shared, library = CodeLibrary.shared
        let kept = (feeds.book, feeds.bench, feeds.manufacturers, shortcuts.shortcuts)
        let makino = try XCTUnwrap(library.machine(id: "MakinoF5"))
        XCTAssertNil(library.importedDate(makino, .gCode), "The test needs the built-in G codes")
        defer {
            (feeds.book, feeds.bench, feeds.manufacturers, shortcuts.shortcuts) = kept
            library.restoreBuiltIn(makino, .gCode)
        }
        let old = ToolSnapshot(id: UUID(), name: "Old EM", diameterInches: 0.5, fluteCount: 4,
                               materials: [MaterialSnapshot(id: UUID(), name: "6061", surfaceFeetPerMinute: 900)])
        LibraryController.insert(old, in: context)
        try context.save()

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        let store = TransferStore(url: url)
        let before = store.state(in: context)
        XCTAssertEqual(before.codes.count, library.machines.reduce(0) { $0 + $1.kinds.count })

        let files = [
            PickedFile(name: "MyTools.csv", data: Data("Tool ID,Type,Name,Manufacturer,Diameter in\n\(old.id.uuidString),endMill,Old EM,,0.25\n,drill,New drill,Test Maker 7,0.201\n".utf8)),
            PickedFile(name: "Machines.csv", data: Data("Name,Type,Max RPM\nTest lathe 7,Lathe,4000\n".utf8)),
            PickedFile(name: "MakinoF5_GCodes.csv", data: Data("Code,Name\nG0,Test rapid\n".utf8)),
            PickedFile(name: "NXShortcuts.csv", data: Data("Keys,Command\nF2,Test command 7\n".utf8)),
        ]
        let read = TransferReader.read(files, state: before, machines: library.machines, now: Timestamp.now())
        XCTAssertEqual(read.files.map(\.state), Array(repeating: .ready, count: 4))
        let plans = DataImport.plan(read.incoming, state: before)
        let results = try store.apply(read.incoming, state: before, plans: plans, decisions: DataImport.startingDecisions(plans), in: context)
        XCTAssertEqual(results.reduce(0) { $0 + $1.changes }, 5)

        let after = store.state(in: context)
        XCTAssertEqual(Set(after.tools.map(\.name)), ["Old EM", "New drill"])
        XCTAssertEqual(after.tools.first { $0.id == old.id }?.diameterInches, 0.25)
        XCTAssertEqual(after.tools.first { $0.id == old.id }?.materials.count, 1, "The sheet has no Material column, so the materials stay")
        XCTAssertTrue(after.machines.contains { $0.name == "Test lathe 7" })
        XCTAssertTrue(after.manufacturers.contains("Test Maker 7"))
        XCTAssertEqual(library.entries(makino, of: .gCode).map(\.name), ["Test rapid"])
        XCTAssertTrue(after.nxShortcuts.contains { $0.command == "Test command 7" })

        // A new store reads the saved undo, as after a relaunch.
        let relaunched = TransferStore(url: url)
        XCTAssertEqual(relaunched.undo?.changes, 5)
        try relaunched.undoLastImport(in: context)
        let undone = relaunched.state(in: context)
        XCTAssertEqual(undone.tools, before.tools)
        XCTAssertEqual(undone.machines, before.machines)
        XCTAssertEqual(undone.manufacturers, before.manufacturers)
        XCTAssertEqual(undone.codes, before.codes)
        XCTAssertEqual(undone.nxShortcuts, before.nxShortcuts)
        XCTAssertNil(library.importedDate(makino, .gCode))
        XCTAssertNil(TransferStore(url: url).undo)
    }

    /// Each category has its own file, a wrong file changes nothing, and picks made in one category outlast a file chosen for another.
    func testAFileForEachCategory() throws {
        let state = TransferState(tools: [], machines: [MachineProfile(id: "m", name: "Mill")], manufacturers: ["OSG"], codes: [], nxShortcuts: [])
        func file(_ name: String, _ text: String) -> PickedFile { PickedFile(name: name, data: Data(text.utf8)) }
        let session = ImportSession(state: state)
        XCTAssertTrue(session.plans.isEmpty)
        session.choose([file("MyTools.csv", "Type,Name\nendMill,A\ndrill,B\n")], for: .tools)
        XCTAssertEqual(session.changeCount, 2)
        session.decisions.off[.tools] = ["0"]
        XCTAssertEqual(session.changeCount, 1)

        session.choose([file("NX.csv", "Keys,Command\nF9,Do it\n")], for: .machines)
        XCTAssertEqual(session.problems[.machines], "NX.csv is an NX Shortcuts file, not Machines.")
        XCTAssertNil(session.plan(.machines))
        session.choose([file("Machines.csv", "Name,Max RPM\nMill,9000\n")], for: .machines)
        XCTAssertNil(session.problems[.machines])
        XCTAssertEqual(session.changeCount, 2, "The tool turned off stays off")
        session.choose([file("Empty.csv", "")], for: .machines)
        XCTAssertEqual(session.problems[.machines], "Empty.csv: The file is empty.")
        XCTAssertEqual(session.files(for: .machines).map(\.name), ["Machines.csv"], "The good file stays")

        // A machine keeps one file for each list, and asks when the name does not say which.
        let codes = "Code,Name\nG0,Rapid\n", lathe = DataCategory.codes("TRL16")
        session.choose([file("GCodes.csv", codes), file("stuff.csv", codes)], for: lathe)
        XCTAssertTrue(session.needsTarget)
        let asking = try XCTUnwrap(session.files(for: lathe).first { $0.name == "stuff.csv" })
        session.setTarget(CodeTarget(machine: "TRL16", kind: .mCode), for: asking.id)
        XCTAssertFalse(session.needsTarget)
        XCTAssertEqual(session.plan(lathe)?.items.count, 2)
        session.choose([file("GCodes 2.csv", codes)], for: lathe)
        XCTAssertEqual(Set(session.files(for: lathe).map(\.name)), ["GCodes 2.csv", "stuff.csv"])

        // The backup fills what has no file of its own. A spreadsheet chosen there goes to its category.
        let backup = LibrarySnapshot(machines: [MachineProfile(id: "x", name: "Other")], manufacturers: ["Kennametal"])
        session.choose([PickedFile(name: "b.json", data: try BackupCodec.encodeJSON(backup))], for: nil)
        XCTAssertEqual(session.plan(.machines)?.items.map(\.item.title), ["Mill"])
        XCTAssertEqual(session.plan(.manufacturers)?.count(.new), 1)
        session.removeFiles(for: .machines)
        XCTAssertEqual(session.plan(.machines)?.items.map(\.item.title), ["Other"])
        session.choose([file("NX.csv", "Keys,Command\nF9,Do it\n")], for: nil)
        XCTAssertEqual(session.files(for: .nxShortcuts).map(\.name), ["NX.csv"])
        XCTAssertEqual(session.backup?.name, "b.json")
    }

    func testExportWritesFiles() throws {
        let snapshot = LibrarySnapshot(machines: [MachineProfile(id: "m", name: "Mill")], manufacturers: ["OSG"])
        let csv = try TransferFileWriter.write(snapshot, format: .csv)
        XCTAssertEqual(csv.map(\.lastPathComponent), ["Machines.csv", "Manufacturers.csv"])
        let json = try TransferFileWriter.write(snapshot, format: .json, date: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(json.map(\.lastPathComponent), ["MasterMachinist-2027-01-15.json"])
        XCTAssertEqual(try BackupCodec.decode(data: Data(contentsOf: json[0])).machines, snapshot.machines)
    }
}
