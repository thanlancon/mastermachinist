import XCTest
@testable import MachinistCore

final class CodeReferenceTests: XCTestCase {
    /// The CSV files the app ships, read from the repository.
    private func shipped(_ kind: CodeKind) throws -> [CodeEntry] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../../App/MasterMachinist/Reference/\(kind.fileName).csv")
            .standardizedFileURL
        let text = try String(contentsOf: url, encoding: .utf8)
        return try CodeReference.entries(kind: kind, csv: text)
    }

    private func allShipped() throws -> [CodeEntry] {
        try CodeKind.allCases.flatMap { try shipped($0) }
    }

    func testCSVReaderHandlesQuotesCommasAndLineBreaks() {
        let text = "\u{FEFF}Code,Name,Example\r\nG1,\"Linear, feed\",\"G1 X1.\nY2.\"\r\n\r\nM6,\"Say \"\"hi\"\"\",\n"
        let rows = CSVReader.rows(text)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0], ["Code", "Name", "Example"])
        XCTAssertEqual(rows[1], ["G1", "Linear, feed", "G1 X1.\nY2."])
        XCTAssertEqual(rows[2], ["M6", "Say \"hi\"", ""])
    }

    func testColumnsFoundByHeaderNameInAnyOrder() throws {
        let csv = "Notes,Name,Code,Related,Extra\nUse G80 after,Drill,G81,G80; G83,Custom value\n,No code row,,,\n"
        let entries = try CodeReference.entries(kind: .gCode, csv: csv)
        XCTAssertEqual(entries.count, 1)
        let e = entries[0]
        XCTAssertEqual(e.code, "G81")
        XCTAssertEqual(e.name, "Drill")
        XCTAssertEqual(e.group, "Other")
        XCTAssertEqual(e.related, ["G80", "G83"])
        XCTAssertEqual(e.details.map(\.label), ["Notes", "Extra"])
    }

    func testMissingCodeColumnIsAnError() {
        XCTAssertThrowsError(try CodeReference.entries(kind: .mCode, csv: "Name\nSpindle\n")) { error in
            XCTAssertEqual(error as? CodeReferenceError, .missingColumn(.mCode, "Code"))
        }
    }

    func testNormalizedCode() {
        XCTAssertEqual(CodeSearch.normalizedCode("m 06"), "M6")
        XCTAssertEqual(CodeSearch.normalizedCode("G01"), "G1")
        XCTAssertEqual(CodeSearch.normalizedCode("g00"), "G0")
        XCTAssertEqual(CodeSearch.normalizedCode("G54.1"), "G54.1")
        XCTAssertEqual(CodeSearch.normalizedCode("G10 L2"), "G10L2")
        XCTAssertEqual(CodeSearch.normalizedCode("#100"), "#100")
    }

    func testShippedFilesLoadWithUniqueCodes() throws {
        for kind in CodeKind.allCases {
            let entries = try shipped(kind)
            XCTAssertGreaterThan(entries.count, 20, kind.fileName)
            let codes = entries.map { CodeSearch.normalizedCode($0.code) }
            XCTAssertEqual(Set(codes).count, codes.count, "\(kind.fileName) has a repeated code")
            XCTAssertTrue(entries.allSatisfy { !$0.name.isEmpty }, "\(kind.fileName) has a row with no name")
        }
    }

    func testShippedRelatedLinksPointToRealEntries() throws {
        let all = try allShipped()
        // A few related names are letters or words (D, H, T) rather than codes; those are allowed.
        let words: Set<String> = ["D", "H", "T", "IF", "WHILE", "ATAN", "FIX", "FUP"]
        for entry in all where entry.kind != .variable {
            for name in entry.related where !words.contains(name) {
                XCTAssertNotNil(CodeSearch.resolve(name, from: entry, in: all), "\(entry.code) -> \(name)")
            }
        }
    }

    func testSearchFindsCodesWithOrWithoutZeros() throws {
        let m = try shipped(.mCode)
        XCTAssertEqual(CodeSearch.search(m, query: "M06").first?.code, "M6")
        XCTAssertEqual(CodeSearch.search(m, query: "m6").first?.code, "M6")
        let g = try shipped(.gCode)
        XCTAssertEqual(CodeSearch.search(g, query: "G01").first?.code, "G1")
        XCTAssertEqual(CodeSearch.search(g, query: "g10 l2").first?.code, "G10 L2")
        let g8 = CodeSearch.search(g, query: "G8").prefix(10).map(\.code)
        XCTAssertEqual(Array(g8.prefix(3)), ["G80", "G81", "G82"])
    }

    func testSearchByWordsAndVariableNumbers() throws {
        let all = try allShipped()
        XCTAssertEqual(CodeSearch.search(all, query: "peck").first.map { $0.code }.map { ["G73", "G83"].contains($0) }, true)
        XCTAssertTrue(CodeSearch.search(all, query: "9862").contains { $0.code == "G65 P9862 B1" })
        XCTAssertEqual(CodeSearch.search(all, query: "#5222").first?.code, "#5221-#5224")
        XCTAssertEqual(CodeSearch.search(all, query: "#14741").first?.name, "G54.1 P38 X Y Z B")
        XCTAssertTrue(CodeSearch.search(all, query: "cutter comp").contains { $0.code == "G41" })
        XCTAssertTrue(CodeSearch.search(all, query: "zzzz nothing").isEmpty)
    }

    func testOtherMachineFlag() throws {
        let m = try shipped(.mCode)
        XCTAssertEqual(m.first { $0.code == "M60" }?.isOtherMachine, true)
        XCTAssertEqual(m.first { $0.code == "M6" }?.isOtherMachine, false)
    }

    func testGroupedKeepsFileOrder() throws {
        let g = try shipped(.gCode)
        let groups = CodeReference.grouped(g)
        XCTAssertEqual(groups.first?.name, "Motion")
        XCTAssertEqual(groups.reduce(0) { $0 + $1.entries.count }, g.count)
    }
}
