import Foundation

// MARK: - CSV

/// Reads comma-separated text: quoted fields, doubled quotes, commas and line breaks inside quotes,
/// CRLF or LF line ends, and a leading byte-order mark.
public enum CSVReader {
    /// The app keeps a code list on the phone as the same table it ships with.
    static func text(_ rows: [[String]]) -> String {
        func field(_ text: String) -> String {
            guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return rows.map { $0.map(field).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    public static func rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text.unicodeScalars)
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.unicodeScalars.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.unicodeScalars.append(c)
                }
            } else {
                switch c {
                case "\"":
                    inQuotes = true
                case ",":
                    row.append(field)
                    field = ""
                case "\r":
                    break
                case "\n":
                    row.append(field)
                    rows.append(row)
                    row = []
                    field = ""
                default:
                    field.unicodeScalars.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        // Drop blank lines.
        return rows.filter { !$0.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }
}

// MARK: - Entries

/// Which reference file an entry came from.
public enum CodeKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case gCode, mCode, macro, variable, probe, parameter

    public var id: String { rawValue }

    /// The kind a file name stands for ("GCodes" -> .gCode), as listed in Machines.csv.
    public init?(fileName: String) {
        let name = fileName.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ".csv", with: "", options: .caseInsensitive)
        guard let kind = CodeKind.allCases.first(where: { $0.fileName.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
        self = kind
    }

    /// The word on the machine page's tab. Short, so six tabs fit across an iPhone.
    public var tabTitle: String {
        switch self {
        case .gCode: return "G"
        case .mCode: return "M"
        case .macro: return "Macro"
        case .variable: return "Vars"
        case .probe: return "Probe"
        case .parameter: return "Params"
        }
    }

    /// The CSV file name in the app bundle, without the extension.
    public var fileName: String {
        switch self {
        case .gCode: return "GCodes"
        case .mCode: return "MCodes"
        case .macro: return "Macro"
        case .variable: return "Variables"
        case .probe: return "Probe"
        case .parameter: return "Parameters"
        }
    }

    public var title: String {
        switch self {
        case .gCode: return "G Code"
        case .mCode: return "M Code"
        case .macro: return "Macro"
        case .variable: return "Variables"
        case .probe: return "Probe"
        case .parameter: return "Parameter"
        }
    }
}

/// One labelled piece of an entry, in the order of the CSV's columns.
public struct CodeField: Hashable, Sendable {
    public let label: String
    public let value: String

    /// Syntax and examples are program text: shown in a fixed-width font with a Copy button.
    public var isProgramText: Bool {
        let l = label.lowercased()
        return l == "syntax" || l == "example" || l == "examples"
    }
}

/// One letter of a code's syntax and what it means, from the Letters column:
/// "X: Hole position X; B: Mode, 3 = length and radius [#2]". A trailing [#n] (or [Pn] on Milltronics controls)
/// is the macro variable the letter fills. In Parameters.csv each part is a bit or an axis, and a trailing [=v] is
/// the value set on this machine.
public struct CodeLetter: Hashable, Sendable {
    public let letter: String
    public let meaning: String
    public let variable: String

    public init(letter: String, meaning: String, variable: String = "") {
        self.letter = letter
        self.meaning = meaning
        self.variable = variable
    }

    /// Splits a Letters cell on ";". Each part is "KEY: meaning"; a part with no key keeps its text as the meaning.
    public static func parse(_ text: String) -> [CodeLetter] {
        text.split(separator: ";").compactMap { raw in
            var part = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !part.isEmpty else { return nil }
            var variable = ""
            if part.hasSuffix("]"), let open = part.lastIndex(of: "[") {
                let inside = part[part.index(after: open)..<part.index(before: part.endIndex)].trimmingCharacters(in: .whitespaces)
                if inside.hasPrefix("#") || (inside.hasPrefix("P") && inside.count > 1 && inside.dropFirst().allSatisfy(\.isNumber)) {
                    variable = inside
                    part = part[..<open].trimmingCharacters(in: .whitespaces)
                } else if inside.hasPrefix("="), inside.count > 1 {
                    variable = inside.dropFirst().trimmingCharacters(in: .whitespaces)
                    part = part[..<open].trimmingCharacters(in: .whitespaces)
                }
            }
            if let colon = part.firstIndex(of: ":") {
                let key = part[..<colon].trimmingCharacters(in: .whitespaces)
                let meaning = part[part.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !key.isEmpty, key.count <= 24, !meaning.isEmpty {
                    return CodeLetter(letter: key, meaning: meaning, variable: variable)
                }
            }
            return CodeLetter(letter: "", meaning: part, variable: variable)
        }
    }
}

/// A machine in the G-Code menu, from Machines.csv: its name, a short line under it, and which files it has.
public struct CodeMachine: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let details: String
    public let kinds: [CodeKind]

    public init(id: String, name: String, details: String, kinds: [CodeKind]) {
        self.id = id
        self.name = name
        self.details = details
        self.kinds = kinds
    }

    /// The bundled file for one kind: "<ID>_<FileName>.csv".
    public func bundleName(_ kind: CodeKind) -> String { "\(id)_\(kind.fileName)" }

    /// Reads Machines.csv (columns ID, Name, Details, Files). Files lists file names split by ";".
    public static func parse(_ csv: String) -> [CodeMachine] {
        let rows = CSVReader.rows(csv)
        guard let header = rows.first else { return [] }
        let lower = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func index(_ name: String) -> Int? { lower.firstIndex(of: name) }
        guard let idIndex = index("id") else { return [] }
        let nameIndex = index("name"), detailsIndex = index("details"), filesIndex = index("files")
        return rows.dropFirst().compactMap { row in
            func cell(_ i: Int?) -> String {
                guard let i, i < row.count else { return "" }
                return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let id = cell(idIndex)
            guard !id.isEmpty else { return nil }
            let kinds = cell(filesIndex).split(separator: ";").compactMap { CodeKind(fileName: String($0)) }
            let name = cell(nameIndex)
            return CodeMachine(id: id, name: name.isEmpty ? id : name, details: cell(detailsIndex),
                               kinds: kinds.isEmpty ? [.gCode, .mCode] : kinds)
        }
    }
}

public struct CodeEntry: Identifiable, Hashable, Sendable {
    public let id: String
    /// The machine this entry belongs to (CodeMachine.id), or "" when read on its own.
    public let machine: String
    public let kind: CodeKind
    public let code: String
    public let name: String
    public let group: String
    public let summary: String
    public let availability: String
    public let related: [String]
    public let keywords: String
    /// Each letter of the syntax and what it means (the Letters or Arguments column).
    public let letters: [CodeLetter]
    /// Every other filled column, in file order (Syntax, Example, Notes, ...).
    public let details: [CodeField]

    /// Codes that only belong to other machines, or that the Makino table does not list for this control.
    public var isOtherMachine: Bool {
        let a = availability.lowercased()
        return a.contains("other") || a.contains("not listed")
    }
}

public struct CodeGroup: Identifiable, Sendable {
    public let name: String
    public let entries: [CodeEntry]
    public var id: String { name }
}

public enum CodeReferenceError: Error, Equatable, CustomStringConvertible {
    case empty(CodeKind)
    case missingColumn(CodeKind, String)

    public var description: String {
        switch self {
        case .empty(let kind): return "\(kind.fileName) has no rows."
        case .missingColumn(let kind, let name): return "\(kind.fileName) has no \(name) column."
        }
    }
}

public enum CodeReference {
    /// Column names that are not shown as detail sections.
    private static let codeColumns: Set<String> = ["code", "variable", "item"]
    private static let special: Set<String> = ["name", "group", "summary", "availability", "applies to", "related", "keywords", "letters", "arguments"]

    /// Builds entries from one CSV file. Columns are found by their header names, so columns can be
    /// added, removed or moved in the file. Rows without a code are skipped.
    public static func entries(kind: CodeKind, csv: String, machine: String = "") throws -> [CodeEntry] {
        let rows = CSVReader.rows(csv)
        guard let header = rows.first else { throw CodeReferenceError.empty(kind) }
        let names = header.map { $0.trimmingCharacters(in: .whitespaces) }
        let lower = names.map { $0.lowercased() }
        guard let codeIndex = lower.firstIndex(where: { codeColumns.contains($0) }) else {
            throw CodeReferenceError.missingColumn(kind, "Code")
        }
        func index(_ name: String) -> Int? { lower.firstIndex(of: name) }
        let nameIndex = index("name")
        let groupIndex = index("group")
        let summaryIndex = index("summary")
        let availabilityIndex = index("availability") ?? index("applies to")
        let relatedIndex = index("related")
        let keywordsIndex = index("keywords")
        let lettersIndex = index("letters") ?? index("arguments")

        var result: [CodeEntry] = []
        var used = Set<String>()
        for row in rows.dropFirst() {
            func cell(_ i: Int?) -> String {
                guard let i, i < row.count else { return "" }
                return row[i].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let code = cell(codeIndex)
            guard !code.isEmpty else { continue }
            var details: [CodeField] = []
            for (i, label) in names.enumerated() where i != codeIndex && !special.contains(lower[i]) {
                let value = cell(i)
                if !value.isEmpty { details.append(CodeField(label: label, value: value)) }
            }
            let prefix = machine.isEmpty ? "" : "\(machine)/"
            var id = "\(prefix)\(kind.rawValue):\(code)"
            var n = 2
            while used.contains(id) {
                id = "\(prefix)\(kind.rawValue):\(code)#\(n)"
                n += 1
            }
            used.insert(id)
            let related = cell(relatedIndex)
                .split(separator: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            result.append(CodeEntry(
                id: id,
                machine: machine,
                kind: kind,
                code: code,
                name: cell(nameIndex),
                group: cell(groupIndex).isEmpty ? "Other" : cell(groupIndex),
                summary: cell(summaryIndex),
                availability: cell(availabilityIndex),
                related: related,
                keywords: cell(keywordsIndex),
                letters: CodeLetter.parse(cell(lettersIndex)),
                details: details
            ))
        }
        return result
    }

    /// Groups in the order they first appear.
    public static func grouped(_ entries: [CodeEntry]) -> [CodeGroup] {
        var order: [String] = []
        var map: [String: [CodeEntry]] = [:]
        for e in entries {
            if map[e.group] == nil { order.append(e.group) }
            map[e.group, default: []].append(e)
        }
        return order.map { CodeGroup(name: $0, entries: map[$0] ?? []) }
    }
}

// MARK: - Search

public enum CodeSearch {
    /// Upper case, no spaces, and no leading zeros after a G or M: "m 06" -> "M6", "G01" -> "G1".
    public static func normalizedCode(_ text: String) -> String {
        let compact = text.uppercased().filter { !$0.isWhitespace }
        guard let first = compact.first, first == "G" || first == "M" || first == "O" else { return compact }
        let rest = compact.dropFirst()
        let digits = rest.prefix { $0.isNumber }
        guard !digits.isEmpty else { return compact }
        let trimmed = digits.drop { $0 == "0" }
        let number = trimmed.isEmpty ? "0" : String(trimmed)
        return String(first) + number + rest.dropFirst(digits.count)
    }

    /// The numbers a code covers: "#5221-#5224" covers 5221...5224, "#100" covers 100.
    static func variableRange(_ code: String) -> ClosedRange<Int>? {
        let parts = code.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }
        func number(_ s: String) -> Int? {
            guard s.hasPrefix("#") else { return nil }
            return Int(s.dropFirst())
        }
        if parts.count == 1, let n = number(parts[0]) { return n...n }
        if parts.count == 2, let a = number(parts[0]), let b = number(parts[1]), a <= b { return a...b }
        return nil
    }

    /// A control parameter number typed any usual way: "1430", "01430", "N1430", "No. 1430", "parameter 1430".
    static func parameterNumber(_ text: String) -> Int? {
        var t = text.uppercased().filter { !$0.isWhitespace && $0 != "." }
        for prefix in ["PARAMETER", "PARAM", "PRM"] where t.hasPrefix(prefix) {
            t.removeFirst(prefix.count)
            break
        }
        for prefix in ["NO", "N"] where t.hasPrefix(prefix) {
            t.removeFirst(prefix.count)
            break
        }
        guard !t.isEmpty, t.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(t)
    }

    /// Lower is better; nil = no match.
    public static func rank(_ entry: CodeEntry, query: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return 100 }
        let nq = normalizedCode(q)
        // Codes like "G10 L2" or "G66 / G67": compare each part too.
        let codeParts = entry.code.components(separatedBy: CharacterSet(charactersIn: "/")).map { normalizedCode($0) }
        let wholeCode = normalizedCode(entry.code)
        if wholeCode == nq || codeParts.contains(nq) { return 0 }
        if entry.kind == .parameter, let n = parameterNumber(q), n == Int(entry.code) { return 0 }
        if nq.hasPrefix("#"), let n = Int(nq.dropFirst()), let range = variableRange(entry.code), range.contains(n) {
            return 1
        }
        if wholeCode.hasPrefix(nq) || codeParts.contains(where: { $0.hasPrefix(nq) }) { return 2 }
        let words = q.lowercased().split(separator: " ").map(String.init)
        let name = entry.name.lowercased()
        if words.allSatisfy({ name.contains($0) }) { return 3 }
        let text = ([entry.code, entry.name, entry.group, entry.summary, entry.keywords, entry.availability]
            + entry.details.map(\.value) + entry.letters.map(\.meaning)).joined(separator: " ").lowercased()
        if words.allSatisfy({ text.contains($0) }) { return 4 }
        return nil
    }

    /// Matching entries, best first; ties keep file order.
    public static func search(_ entries: [CodeEntry], query: String) -> [CodeEntry] {
        entries.enumerated()
            .compactMap { item -> (Int, Int, CodeEntry)? in
                guard let r = rank(item.element, query: query) else { return nil }
                return (r, item.offset, item.element)
            }
            .sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
            .map(\.2)
    }

    /// The entry a "Related" name points to, preferring the same file.
    public static func resolve(_ name: String, from entry: CodeEntry, in all: [CodeEntry]) -> CodeEntry? {
        let target = normalizedCode(name)
        let number = target.hasPrefix("#") ? Int(target.dropFirst()) : nil
        let matches = all.filter { e in
            guard e.id != entry.id else { return false }
            if normalizedCode(e.code) == target { return true }
            if e.code.components(separatedBy: "/").map({ normalizedCode($0) }).contains(target) { return true }
            if let number, let range = variableRange(e.code), range.contains(number) { return true }
            return false
        }
        return matches.first { $0.kind == entry.kind } ?? matches.first
    }
}
