import Foundation

// MARK: - CSV

/// Reads comma-separated text: quoted fields, doubled quotes, commas and line breaks inside quotes,
/// CRLF or LF line ends, and a leading byte-order mark.
public enum CSVReader {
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
    case gCode, mCode, macro, variable

    public var id: String { rawValue }

    /// The CSV file name in the app bundle, without the extension.
    public var fileName: String {
        switch self {
        case .gCode: return "GCodes"
        case .mCode: return "MCodes"
        case .macro: return "Macro"
        case .variable: return "Variables"
        }
    }

    public var title: String {
        switch self {
        case .gCode: return "G Code"
        case .mCode: return "M Code"
        case .macro: return "Macro"
        case .variable: return "Variables"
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

public struct CodeEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: CodeKind
    public let code: String
    public let name: String
    public let group: String
    public let summary: String
    public let availability: String
    public let related: [String]
    public let keywords: String
    /// Every other filled column, in file order (Syntax, Arguments, Example, Notes, ...).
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
        case .empty(let kind): return "\(kind.fileName).csv has no rows."
        case .missingColumn(let kind, let name): return "\(kind.fileName).csv has no \(name) column."
        }
    }
}

public enum CodeReference {
    /// Column names that are not shown as detail sections.
    private static let codeColumns: Set<String> = ["code", "variable", "item"]
    private static let special: Set<String> = ["name", "group", "summary", "availability", "applies to", "related", "keywords"]

    /// Builds entries from one CSV file. Columns are found by their header names, so columns can be
    /// added, removed or moved in the file. Rows without a code are skipped.
    public static func entries(kind: CodeKind, csv: String) throws -> [CodeEntry] {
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
            var id = "\(kind.rawValue):\(code)"
            var n = 2
            while used.contains(id) {
                id = "\(kind.rawValue):\(code)#\(n)"
                n += 1
            }
            used.insert(id)
            let related = cell(relatedIndex)
                .split(separator: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            result.append(CodeEntry(
                id: id,
                kind: kind,
                code: code,
                name: cell(nameIndex),
                group: cell(groupIndex).isEmpty ? "Other" : cell(groupIndex),
                summary: cell(summaryIndex),
                availability: cell(availabilityIndex),
                related: related,
                keywords: cell(keywordsIndex),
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

    /// Lower is better; nil = no match.
    public static func rank(_ entry: CodeEntry, query: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return 100 }
        let nq = normalizedCode(q)
        // Codes like "G10 L2" or "G66 / G67": compare each part too.
        let codeParts = entry.code.components(separatedBy: CharacterSet(charactersIn: "/")).map { normalizedCode($0) }
        let wholeCode = normalizedCode(entry.code)
        if wholeCode == nq || codeParts.contains(nq) { return 0 }
        if nq.hasPrefix("#"), let n = Int(nq.dropFirst()), let range = variableRange(entry.code), range.contains(n) {
            return 1
        }
        if wholeCode.hasPrefix(nq) || codeParts.contains(where: { $0.hasPrefix(nq) }) { return 2 }
        let words = q.lowercased().split(separator: " ").map(String.init)
        let name = entry.name.lowercased()
        if words.allSatisfy({ name.contains($0) }) { return 3 }
        let text = ([entry.code, entry.name, entry.group, entry.summary, entry.keywords, entry.availability]
            + entry.details.map(\.value)).joined(separator: " ").lowercased()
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
