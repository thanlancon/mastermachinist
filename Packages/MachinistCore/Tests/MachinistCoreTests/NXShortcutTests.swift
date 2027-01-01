import XCTest
@testable import MachinistCore

final class NXShortcutTests: XCTestCase {
    private static let shippedURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("../../../../App/MasterMachinist/Reference/NXShortcuts.csv")
        .standardizedFileURL

    private func shipped() throws -> [NXShortcut] {
        try NXShortcutList.parse(try String(contentsOf: Self.shippedURL, encoding: .utf8))
    }

    func testShippedDefaultsReadAndHaveNoDuplicateKeys() throws {
        let list = try shipped()
        XCTAssertGreaterThanOrEqual(list.count, 80)
        for s in list {
            XCTAssertTrue(s.isComplete, "\(s.command) is missing keys or a command")
            XCTAssertFalse(s.group.isEmpty, "\(s.command) has no group")
            XCTAssertTrue(NXShortcutList.sameKeys(s.keys, in: list, except: s.id).isEmpty, "\(s.keys) is used twice")
        }
        let save = try XCTUnwrap(list.first { $0.command == "Save" })
        XCTAssertEqual(save.keys, "Ctrl+S")
        XCTAssertEqual(save.group, "File")
        XCTAssertTrue(list.contains { $0.keys == "Ctrl+Alt+M" && $0.command == "Manufacturing" })
        XCTAssertEqual(NXShortcutList.groups(list).first, "File")
    }

    func testColumnsByNameAndBlankRowsSkipped() throws {
        let csv = "Notes,Command,Keys\n\"Hides it, fast\",Hide,Ctrl+B\n,,\nno keys,Thing,\n"
        let list = try NXShortcutList.parse(csv)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].command, "Hide")
        XCTAssertEqual(list[0].notes, "Hides it, fast")
        XCTAssertEqual(list[0].groupTitle, NXShortcut.defaultGroup)
    }

    func testMissingColumnsAndEmptyFilesAreRefused() {
        XCTAssertThrowsError(try NXShortcutList.parse("Group,Command\nFile,Save\n")) {
            XCTAssertEqual($0 as? NXShortcutError, .missingColumn("Keys"))
        }
        XCTAssertThrowsError(try NXShortcutList.parse("Keys,Command\n")) {
            XCTAssertEqual($0 as? NXShortcutError, .noRows)
        }
        XCTAssertThrowsError(try NXShortcutList.parse(""))
    }

    func testCSVRoundTrip() throws {
        let list = [
            NXShortcut(group: "Edit", keys: "Ctrl+J", command: "Object Display", notes: "Color, layer, and \"translucency\""),
            NXShortcut(group: "", keys: "Ctrl+Shift+E", command: "Export Parasolid"),
        ]
        let back = try NXShortcutList.parse(NXShortcutList.csv(list))
        XCTAssertEqual(back.map(\.notes), list.map(\.notes))
        XCTAssertEqual(back.map(\.keys), list.map(\.keys))
        XCTAssertEqual(back.map(\.group), list.map(\.group))
    }

    func testKeyParts() {
        XCTAssertEqual(NXShortcutList.keyParts("Ctrl+Shift+A"), ["Ctrl", "Shift", "A"])
        XCTAssertEqual(NXShortcutList.keyParts(" Ctrl + B "), ["Ctrl", "B"])
        XCTAssertEqual(NXShortcutList.keyParts("Ctrl++"), ["Ctrl", "+"])
        XCTAssertEqual(NXShortcutList.keyParts("F8"), ["F8"])
        XCTAssertEqual(NXShortcutList.keyParts(""), [])
    }

    func testSearchByCommandKeysAndNotes() throws {
        let list = try shipped()
        XCTAssertTrue(NXShortcutList.search(list, query: "ctrl+b").contains { $0.command == "Hide" })
        XCTAssertTrue(NXShortcutList.search(list, query: "ctrl b").contains { $0.command == "Hide" })
        // Keys match whole keys: "ctrl+b" does not find Ctrl+D (Debug Grip has a "b" in its name).
        let keyHits = NXShortcutList.search(list, query: "ctrl+b")
        XCTAssertTrue(keyHits.allSatisfy { $0.keyParts.contains("Ctrl") && $0.keyParts.contains("B") }, "\(keyHits.map(\.keys))")
        XCTAssertEqual(Set(keyHits.map(\.keys)), ["Ctrl+B", "Ctrl+Shift+B"])
        let f8 = NXShortcutList.search(list, query: "f8")
        XCTAssertTrue(f8.contains { $0.command == "Snap View" })
        XCTAssertFalse(f8.contains { $0.keys == "F5" })
        XCTAssertTrue(NXShortcutList.search(list, query: "hide").contains { $0.command == "Immediate Hide" })
        XCTAssertTrue(NXShortcutList.search(list, query: "manufacturing").contains { $0.keys == "Ctrl+Alt+M" })
        XCTAssertTrue(NXShortcutList.search(list, query: "CAM").contains { $0.keys == "Ctrl+Alt+M" })
        XCTAssertEqual(NXShortcutList.search(list, query: "  ").count, list.count)
        XCTAssertTrue(NXShortcutList.search(list, query: "zzzz nothing").isEmpty)
    }

    func testGroupedKeepsOrder() {
        let list = [
            NXShortcut(group: "View", keys: "F6", command: "Zoom"),
            NXShortcut(group: "File", keys: "Ctrl+S", command: "Save"),
            NXShortcut(group: "View", keys: "F7", command: "Rotate"),
        ]
        let groups = NXShortcutList.grouped(list)
        XCTAssertEqual(groups.map(\.group), ["View", "File"])
        XCTAssertEqual(groups[0].shortcuts.map(\.command), ["Zoom", "Rotate"])
    }

    func testSameKeysFindsDuplicates() {
        let a = NXShortcut(group: "Edit", keys: "Ctrl+B", command: "Hide")
        let list = [a, NXShortcut(group: "X", keys: "F8", command: "Snap")]
        XCTAssertEqual(NXShortcutList.sameKeys("ctrl + b", in: list).map(\.command), ["Hide"])
        XCTAssertTrue(NXShortcutList.sameKeys("Ctrl+B", in: list, except: a.id).isEmpty)
    }
}
