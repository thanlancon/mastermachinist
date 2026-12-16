import XCTest
import MachinistCore
@testable import MasterMachinist

/// The Codes reference reads the app's CSV files, and an imported file replaces one until restored.
@MainActor
final class CodeLibraryTests: XCTestCase {
    private func makeLibrary() -> (CodeLibrary, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        return (CodeLibrary(bundle: .main, folder: folder), folder)
    }

    func testBundledFilesLoad() {
        let (library, _) = makeLibrary()
        XCTAssertTrue(library.problems.isEmpty, library.problems.joined(separator: "\n"))
        for kind in CodeKind.allCases {
            XCTAssertFalse(library.entries(of: kind).isEmpty, kind.fileName)
            XCTAssertNil(library.importedDate(kind))
        }
    }

    func testImportReplacesOneFileUntilRestored() throws {
        let (library, _) = makeLibrary()
        let builtIn = library.entries(of: .gCode).count
        let mCount = library.entries(of: .mCode).count
        let csv = "Code,Name,Group,Summary,Shop Note\r\nG0,Rapid,Motion,Fast move,Watch the clamps\r\nG1,Feed,Motion,Cut,\r\n"
        let count = try library.importFile(Data(csv.utf8), as: .gCode)
        XCTAssertEqual(count, 2)
        XCTAssertEqual(library.entries(of: .gCode).count, 2)
        XCTAssertEqual(library.entries(of: .mCode).count, mCount, "Other files stay")
        XCTAssertNotNil(library.importedDate(.gCode))
        let note = library.entries(of: .gCode).first?.details.first
        XCTAssertEqual(note?.label, "Shop Note")
        XCTAssertEqual(note?.value, "Watch the clamps")

        library.restoreBuiltIn(.gCode)
        XCTAssertEqual(library.entries(of: .gCode).count, builtIn)
        XCTAssertNil(library.importedDate(.gCode))
    }

    func testBadFileIsRejectedAndOldFileStays() {
        let (library, _) = makeLibrary()
        let before = library.entries(of: .mCode).count
        XCTAssertThrowsError(try library.importFile(Data("Name,Summary\nSpindle,On\n".utf8), as: .mCode))
        XCTAssertThrowsError(try library.importFile(Data("Code,Name\n".utf8), as: .mCode))
        XCTAssertEqual(library.entries(of: .mCode).count, before)
        XCTAssertNil(library.importedDate(.mCode))
    }

    func testImportedFileSurvivesANewLibrary() throws {
        let (library, folder) = makeLibrary()
        try library.importFile(Data("Variable,Name\n#100,Counter\n".utf8), as: .variable)
        let again = CodeLibrary(bundle: .main, folder: folder)
        XCTAssertEqual(again.entries(of: .variable).map(\.code), ["#100"])
    }
}
