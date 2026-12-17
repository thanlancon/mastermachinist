import XCTest
import MachinistCore
@testable import MasterMachinist

/// The G-Code reference reads Machines.csv and each machine's CSV files; an imported file replaces one until restored.
@MainActor
final class CodeLibraryTests: XCTestCase {
    private func makeLibrary() -> (CodeLibrary, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        return (CodeLibrary(bundle: .main, folder: folder), folder)
    }

    private func machine(_ library: CodeLibrary, _ id: String) throws -> CodeMachine {
        try XCTUnwrap(library.machine(id: id), "No machine \(id) in Machines.csv")
    }

    func testBundledFilesLoad() throws {
        let (library, _) = makeLibrary()
        XCTAssertEqual(library.machines.map(\.id), ["MakinoF5", "MilltronicsVM", "TRL16"])
        for machine in library.machines {
            XCTAssertTrue(library.problems(machine).isEmpty, library.problems(machine).joined(separator: "\n"))
            for kind in machine.kinds {
                XCTAssertFalse(library.entries(machine, of: kind).isEmpty, "\(machine.id) \(kind.fileName)")
                XCTAssertNil(library.importedDate(machine, kind))
            }
        }
        XCTAssertEqual(try machine(library, "MilltronicsVM").kinds, [.gCode, .mCode, .probe])
    }

    func testImportReplacesOneFileOfOneMachineUntilRestored() throws {
        let (library, _) = makeLibrary()
        let makino = try machine(library, "MakinoF5")
        let vm = try machine(library, "MilltronicsVM")
        let builtIn = library.entries(makino, of: .gCode).count
        let mCount = library.entries(makino, of: .mCode).count
        let vmCount = library.entries(vm, of: .gCode).count
        let csv = "Code,Name,Group,Summary,Letters,Shop Note\r\nG0,Rapid,Motion,Fast move,X: end X; Y: end Y,Watch the clamps\r\nG1,Feed,Motion,Cut,,\r\n"
        let count = try library.importFile(Data(csv.utf8), machine: makino, as: .gCode)
        XCTAssertEqual(count, 2)
        XCTAssertEqual(library.entries(makino, of: .gCode).count, 2)
        XCTAssertEqual(library.entries(makino, of: .mCode).count, mCount, "Other files stay")
        XCTAssertEqual(library.entries(vm, of: .gCode).count, vmCount, "Other machines stay")
        XCTAssertNotNil(library.importedDate(makino, .gCode))
        let first = library.entries(makino, of: .gCode).first
        XCTAssertEqual(first?.letters.map(\.letter), ["X", "Y"])
        XCTAssertEqual(first?.details.first?.label, "Shop Note")
        XCTAssertEqual(first?.details.first?.value, "Watch the clamps")

        library.restoreBuiltIn(makino, .gCode)
        XCTAssertEqual(library.entries(makino, of: .gCode).count, builtIn)
        XCTAssertNil(library.importedDate(makino, .gCode))
    }

    func testBadFileIsRejectedAndOldFileStays() throws {
        let (library, _) = makeLibrary()
        let trl = try machine(library, "TRL16")
        let before = library.entries(trl, of: .mCode).count
        XCTAssertThrowsError(try library.importFile(Data("Name,Summary\nSpindle,On\n".utf8), machine: trl, as: .mCode))
        XCTAssertThrowsError(try library.importFile(Data("Code,Name\n".utf8), machine: trl, as: .mCode))
        XCTAssertEqual(library.entries(trl, of: .mCode).count, before)
        XCTAssertNil(library.importedDate(trl, .mCode))
    }

    func testImportedFileSurvivesANewLibrary() throws {
        let (library, folder) = makeLibrary()
        let makino = try machine(library, "MakinoF5")
        try library.importFile(Data("Variable,Name\n#100,Counter\n".utf8), machine: makino, as: .variable)
        let again = CodeLibrary(bundle: .main, folder: folder)
        XCTAssertEqual(again.entries(makino, of: .variable).map(\.code), ["#100"])
    }

    func testOldSingleSetImportMovesToTheFirstMachine() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("Code,Name\nM6,Change\n".utf8).write(to: folder.appendingPathComponent("MCodes.csv"))
        let library = CodeLibrary(bundle: .main, folder: folder)
        let makino = try machine(library, "MakinoF5")
        XCTAssertEqual(library.entries(makino, of: .mCode).map(\.code), ["M6"])
    }
}
