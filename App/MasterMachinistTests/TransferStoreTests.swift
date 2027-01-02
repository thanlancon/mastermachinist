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

        var changed = old
        changed.diameterInches = 0.25
        let code = try XCTUnwrap(CodeFileSnapshot(machine: makino.id, kind: .gCode, csv: "Code,Name\nG0,Test rapid\n"))
        let data = try BackupCodec.encodeJSON(LibrarySnapshot(
            tools: [changed, ToolSnapshot(id: UUID(), kind: .drill, name: "New drill", maker: "Test Maker 7", diameterInches: 0.201)],
            machines: [MachineProfile(id: "test-lathe-7", name: "Test lathe 7")],
            codes: [code],
            nxShortcuts: [NXShortcut(group: "Mine", keys: "F2", command: "Test command 7")]))
        let read = TransferReader.read(PickedFile(name: "All.json", data: data), machines: library.machines)
        XCTAssertNil(read.problem)
        XCTAssertEqual(read.detail, "4 categories")
        let plans = DataImport.plan(read.incoming, state: before)
        let results = try store.apply(read.incoming, state: before, plans: plans, decisions: DataImport.startingDecisions(plans), in: context)
        XCTAssertEqual(results.reduce(0) { $0 + $1.changes }, 5)

        let after = store.state(in: context)
        XCTAssertEqual(Set(after.tools.map(\.name)), ["Old EM", "New drill"])
        XCTAssertEqual(after.tools.first { $0.id == old.id }?.diameterInches, 0.25)
        XCTAssertEqual(after.tools.first { $0.id == old.id }?.materials.count, 1)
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

    /// A wrong file says why and brings in nothing. Another file takes its place, and a list's own menu starts with only that list.
    func testImportSessionReadsOneFile() throws {
        let state = TransferState(tools: [], machines: [MachineProfile(id: "m", name: "Mill")], manufacturers: ["OSG"], codes: [], nxShortcuts: [])
        let session = ImportSession(file: PickedFile(name: "MyTools.csv", data: Data("Type,Name\nendMill,A\n".utf8)), state: state)
        XCTAssertEqual(session.file.problem, "This is not a JSON file. Use a file exported from this app.")
        XCTAssertTrue(session.plans.isEmpty)
        XCTAssertEqual(session.changeCount, 0)

        let data = try BackupCodec.encodeJSON(LibrarySnapshot(
            tools: [ToolSnapshot(id: UUID(), name: "A"), ToolSnapshot(id: UUID(), name: "B")],
            manufacturers: ["OSG", "Kennametal"],
            nxShortcuts: [NXShortcut(group: "Mine", keys: "F9", command: "Do it")]))
        let good = PickedFile(name: "All.json", data: data)
        session.decisions.choice = .keepMine
        session.use(good)
        XCTAssertNil(session.file.problem)
        XCTAssertEqual(session.fileName, "All.json")
        XCTAssertEqual(session.decisions.choice, .keepMine, "The choice outlasts a change of file")
        XCTAssertNil(session.plan(.machines), "Machines are not in the file")
        XCTAssertEqual(session.plan(.manufacturers)?.count(.new), 1)
        XCTAssertEqual(session.changeCount, 4)

        let focused = ImportSession(file: good, focus: .nxShortcuts, state: state)
        XCTAssertEqual(focused.decisions.included, [.nxShortcuts])
        XCTAssertEqual(focused.changeCount, 1)
    }

    func testExportWritesOneFile() throws {
        let snapshot = LibrarySnapshot(machines: [MachineProfile(id: "m", name: "Mill")], manufacturers: ["OSG"],
                                       nxShortcuts: [NXShortcut(group: "Mine", keys: "F9", command: "Do it")])
        let url = try TransferFileWriter.write(snapshot, date: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(url.lastPathComponent, "MasterMachinist-2027-01-15.json")
        let read = try BackupCodec.decode(data: Data(contentsOf: url))
        XCTAssertEqual(read.machines, snapshot.machines)
        XCTAssertEqual(read.manufacturers, snapshot.manufacturers)
        XCTAssertEqual(read.nxShortcuts?.map(\.command), ["Do it"])
    }
}
