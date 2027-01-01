import Foundation

/// One Siemens NX keyboard shortcut on the Library's NX Shortcuts list.
public struct NXShortcut: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var group: String
    public var keys: String
    public var command: String
    public var notes: String

    public init(id: UUID = UUID(), group: String, keys: String, command: String, notes: String = "") {
        self.id = id
        self.group = group
        self.keys = keys
        self.command = command
        self.notes = notes
    }

    /// Only keys and command are required, so a list made by hand still reads.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? ""
        keys = try c.decode(String.self, forKey: .keys)
        command = try c.decode(String.self, forKey: .command)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    /// The group a shortcut with no group goes in.
    public static let defaultGroup = "My shortcuts"

    /// The group shown on the list: the typed group, or "My shortcuts" when blank.
    public var groupTitle: String {
        let trimmed = group.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.defaultGroup : trimmed
    }

    /// The keys split for key caps: "Ctrl+Shift+A" -> ["Ctrl", "Shift", "A"]. A lone "+" stays a key.
    public var keyParts: [String] {
        NXShortcutList.keyParts(keys)
    }

    /// True when keys and command are filled in.
    public var isComplete: Bool {
        !keys.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum NXShortcutError: Error, Equatable, CustomStringConvertible {
    case missingColumn(String)
    case noRows

    public var description: String {
        switch self {
        case .missingColumn(let name): return "The header row needs a \(name) column."
        case .noRows: return "The file has no shortcuts in it."
        }
    }
}

public enum NXShortcutList {
    /// Reads NXShortcuts.csv. Columns are found by header name in any order: Keys and Command are needed,
    /// Group and Notes are used when present. Rows missing keys or a command are skipped.
    public static func parse(_ text: String) throws -> [NXShortcut] {
        let rows = CSVReader.rows(text)
        guard let header = rows.first else { throw NXShortcutError.noRows }
        let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func column(_ name: String) -> Int? { names.firstIndex(of: name.lowercased()) }
        guard let keysIndex = column("Keys") else { throw NXShortcutError.missingColumn("Keys") }
        guard let commandIndex = column("Command") else { throw NXShortcutError.missingColumn("Command") }
        let groupIndex = column("Group")
        let notesIndex = column("Notes")
        func value(_ row: [String], _ index: Int?) -> String {
            guard let index, index < row.count else { return "" }
            return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let list = rows.dropFirst().compactMap { row -> NXShortcut? in
            let shortcut = NXShortcut(group: value(row, groupIndex), keys: value(row, keysIndex),
                                      command: value(row, commandIndex), notes: value(row, notesIndex))
            return shortcut.isComplete ? shortcut : nil
        }
        guard !list.isEmpty else { throw NXShortcutError.noRows }
        return list
    }

    /// The list as CSV text with the same columns the app reads (Group, Keys, Command, Notes).
    public static func csv(_ list: [NXShortcut]) -> String {
        func field(_ text: String) -> String {
            guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return text }
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["Group,Keys,Command,Notes"]
        for s in list {
            lines.append([s.group, s.keys, s.command, s.notes].map(field).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func keyParts(_ keys: String) -> [String] {
        let trimmed = keys.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var parts: [String] = []
        var current = ""
        for ch in trimmed {
            if ch == "+" && !current.isEmpty {
                parts.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { parts.append(current.trimmingCharacters(in: .whitespaces)) }
        return parts.filter { !$0.isEmpty }
    }

    /// Shortcuts matching the query. A query made only of key names ("ctrl+b", "ctrl b", "F8", "x")
    /// finds shortcuts that use all those keys. Any other query finds shortcuts whose command, keys, group,
    /// or notes contain every word (case and spacing ignored).
    public static func search(_ list: [NXShortcut], query: String) -> [NXShortcut] {
        let words = normalize(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return list }
        if words.allSatisfy(isKeyName) {
            return list.filter { s in
                let parts = Set(s.keyParts.map { $0.lowercased() })
                return words.allSatisfy { parts.contains($0) }
            }
        }
        return list.filter { s in
            let text = normalize([s.command, s.keys, s.groupTitle, s.notes].joined(separator: " "))
            return words.allSatisfy { text.contains($0) }
        }
    }

    /// True for a word that names a key: one character, F1-F12, or a modifier or named key.
    static func isKeyName(_ word: String) -> Bool {
        if word.count == 1 { return true }
        if word.first == "f", let n = Int(word.dropFirst()), (1...12).contains(n) { return true }
        return ["ctrl", "shift", "alt", "home", "end", "delete", "del", "enter", "esc", "tab", "space"].contains(word)
    }

    /// The list in groups, groups in the order they first appear, shortcuts in list order.
    public static func grouped(_ list: [NXShortcut]) -> [(group: String, shortcuts: [NXShortcut])] {
        var order: [String] = []
        var byGroup: [String: [NXShortcut]] = [:]
        for s in list {
            let g = s.groupTitle
            if byGroup[g] == nil { order.append(g) }
            byGroup[g, default: []].append(s)
        }
        return order.map { ($0, byGroup[$0] ?? []) }
    }

    /// Every group name used, in list order.
    public static func groups(_ list: [NXShortcut]) -> [String] {
        grouped(list).map(\.group)
    }

    /// Other shortcuts already using the same keys (case and spacing ignored).
    public static func sameKeys(_ keys: String, in list: [NXShortcut], except id: UUID? = nil) -> [NXShortcut] {
        let wanted = keyParts(keys).map { $0.lowercased() }
        guard !wanted.isEmpty else { return [] }
        return list.filter { $0.id != id && $0.keyParts.map { $0.lowercased() } == wanted }
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "+", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
