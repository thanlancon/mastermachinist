import XCTest
@testable import MachinistCore

final class CodeReferenceTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("../../../../App/MasterMachinist/Reference")
        .standardizedFileURL

    private func machines() throws -> [CodeMachine] {
        CodeMachine.parse(try String(contentsOf: Self.folder.appendingPathComponent("Machines.csv"), encoding: .utf8))
    }

    /// One CSV file the app ships, read from the repository.
    private func shipped(_ kind: CodeKind, machine: String = "MakinoF5") throws -> [CodeEntry] {
        let url = Self.folder.appendingPathComponent("\(machine)_\(kind.fileName).csv")
        let text = try String(contentsOf: url, encoding: .utf8)
        return try CodeReference.entries(kind: kind, csv: text, machine: machine)
    }

    private func allShipped(machine: String = "MakinoF5") throws -> [CodeEntry] {
        let m = try XCTUnwrap(try machines().first { $0.id == machine })
        return try m.kinds.flatMap { try shipped($0, machine: machine) }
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

    func testMachinesFile() throws {
        let list = try machines()
        XCTAssertEqual(list.map(\.id), ["MakinoF5", "MilltronicsVM", "TRL16"])
        XCTAssertEqual(list.map(\.name), ["Makino F5", "Milltronics VM", "TRL16"])
        XCTAssertEqual(list[0].kinds, [.gCode, .mCode, .macro, .variable, .probe, .parameter])
        XCTAssertEqual(list[1].kinds, [.gCode, .mCode, .probe])
        XCTAssertEqual(list[2].kinds, [.gCode, .mCode])
        XCTAssertEqual(list[1].bundleName(.probe), "MilltronicsVM_Probe")
    }

    func testShippedFilesLoadWithUniqueCodes() throws {
        for machine in try machines() {
            for kind in machine.kinds {
                let name = "\(machine.id)_\(kind.fileName)"
                let entries = try shipped(kind, machine: machine.id)
                XCTAssertGreaterThan(entries.count, kind == .probe ? 5 : 20, name)
                let codes = entries.map { CodeSearch.normalizedCode($0.code) }
                XCTAssertEqual(Set(codes).count, codes.count, "\(name) has a repeated code")
                XCTAssertTrue(entries.allSatisfy { !$0.name.isEmpty }, "\(name) has a row with no name")
                XCTAssertTrue(entries.allSatisfy { $0.id.hasPrefix(machine.id + "/") }, name)
            }
        }
    }

    func testShippedRelatedLinksPointToRealEntries() throws {
        // A few related names are letters or words (D, H, T) rather than codes; those are allowed.
        let words: Set<String> = ["D", "H", "T", "IF", "WHILE", "ATAN", "FIX", "FUP"]
        for machine in try machines() {
            let all = try allShipped(machine: machine.id)
            for entry in all where entry.kind != .variable {
                for name in entry.related where !words.contains(name) {
                    XCTAssertNotNil(CodeSearch.resolve(name, from: entry, in: all), "\(machine.id) \(entry.code) -> \(name)")
                }
            }
        }
    }

    /// Every letter written as "X_" in a code's syntax has a line in Letters saying what it does.
    func testEveryLetterInTheSyntaxIsExplained() throws {
        // A word is one or two letters right before "_" (X_, XC_, AA_), not part of a longer word.
        let regex = try NSRegularExpression(pattern: "(?<![A-Z])([A-Z]{1,2})_")
        for machine in try machines() {
            for entry in try allShipped(machine: machine.id) where entry.kind != .variable {
                guard let syntax = entry.details.first(where: { $0.label.lowercased() == "syntax" })?.value else { continue }
                let range = NSRange(syntax.startIndex..., in: syntax)
                let needed = Set(regex.matches(in: syntax, range: range).compactMap { m in
                    Range(m.range(at: 1), in: syntax).map { String(syntax[$0]) }
                })
                let explained = Set(entry.letters.flatMap { letter in
                    letter.letter.components(separatedBy: CharacterSet(charactersIn: "/, ")).filter { (1...2).contains($0.count) }
                })
                let missing = needed.subtracting(explained).sorted()
                XCTAssertTrue(missing.isEmpty, "\(machine.id) \(entry.code): no Letters line for \(missing.joined(separator: ", "))")
            }
        }
    }

    func testLettersParse() {
        let letters = CodeLetter.parse("X: Hole position X; B: Mode, 3 = length and radius [#2]; I, J: Center offsets;  ; just words; A: Argument A [P1]; Q: See [note]")
        XCTAssertEqual(letters.map(\.letter), ["X", "B", "I, J", "", "A", "Q"])
        XCTAssertEqual(letters[4].variable, "P1")
        XCTAssertEqual(letters[5].variable, "")
        XCTAssertEqual(letters[5].meaning, "See [note]")
        XCTAssertEqual(letters[1].meaning, "Mode, 3 = length and radius")
        XCTAssertEqual(letters[1].variable, "#2")
        XCTAssertEqual(letters[3].meaning, "just words")
    }

    func testLettersColumnIsNotADetail() throws {
        let csv = "Code,Name,Syntax,Letters\nG83,Peck,G83 Z_ Q_,Z: Bottom; Q: Peck depth\n"
        let e = try XCTUnwrap(try CodeReference.entries(kind: .gCode, csv: csv, machine: "M1").first)
        XCTAssertEqual(e.id, "M1/gCode:G83")
        XCTAssertEqual(e.machine, "M1")
        XCTAssertEqual(e.letters.map(\.letter), ["Z", "Q"])
        XCTAssertEqual(e.details.map(\.label), ["Syntax"])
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

    /// The repository is public: the shipped file explains each parameter and never says what a machine is set to.
    func testParametersExplainWithoutValues() throws {
        let all = try shipped(.parameter)
        XCTAssertGreaterThan(all.count, 200)
        for e in all {
            XCTAssertNotNil(Int(e.code), e.code)
            XCTAssertFalse(e.summary.isEmpty, "\(e.code) has no explanation")
            XCTAssertTrue(e.letters.allSatisfy { $0.variable.isEmpty }, "\(e.code) shows a machine's value")
            XCTAssertFalse(e.details.contains { $0.label.lowercased().hasPrefix("on your") }, "\(e.code) shows a machine's value")
        }
    }

    func testParameterNumbersAreFoundHoweverTheyAreTyped() throws {
        let all = try allShipped()
        for query in ["1430", "01430", "N1430", "No. 1430", "parameter 1430", "Param1430"] {
            XCTAssertEqual(CodeSearch.search(all, query: query).first?.id, "MakinoF5/parameter:1430", query)
        }
        XCTAssertEqual(CodeSearch.search(all, query: "parameter 20").first?.code, "0020")
        XCTAssertTrue(CodeSearch.search(all, query: "backlash").contains { $0.code == "1851" })
        XCTAssertNil(CodeSearch.parameterNumber("G83"))
        XCTAssertNil(CodeSearch.parameterNumber("nose"))
    }

    /// A private copy with the machine's values can be imported: bits and axes keep their value.
    func testParameterValuesFromAnImportedFile() throws {
        let csv = "Code,Name,On your F5,Letters\n3401,Decimal point,Bits 7 to 0: 00000001,\"#0 DPI: 0 = one step, 1 = one inch [=1]; #4 MAB: MDI [=1 on X Y]; X: 20 mm\"\n"
        let e = try XCTUnwrap(try CodeReference.entries(kind: .parameter, csv: csv).first)
        XCTAssertEqual(e.letters.map(\.letter), ["#0 DPI", "#4 MAB", "X"])
        XCTAssertEqual(e.letters.map(\.variable), ["1", "1 on X Y", ""])
        XCTAssertEqual(e.letters[0].meaning, "0 = one step, 1 = one inch")
        XCTAssertEqual(e.details.map(\.label), ["On your F5"])
    }
}
