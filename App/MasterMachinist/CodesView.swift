import SwiftUI
import UIKit
import UniformTypeIdentifiers
import MachinistCore

// MARK: - Data

/// The G-Code reference for each machine. Nothing is typed into the code: the machine list comes from
/// Reference/Machines.csv and every entry from that machine's CSV files ("<ID>_GCodes.csv" and so on).
@MainActor
final class CodeLibrary: ObservableObject {
    static let shared = CodeLibrary()

    @Published private(set) var machines: [CodeMachine] = []
    @Published private(set) var entriesByMachine: [String: [CodeEntry]] = [:]
    @Published private(set) var problemsByMachine: [String: [String]] = [:]

    private let bundle: Bundle
    private let folder: URL

    init(bundle: Bundle = .main, folder: URL? = nil) {
        self.bundle = bundle
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CodeReference", isDirectory: true)
        if let url = bundle.url(forResource: "Machines", withExtension: "csv"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            machines = CodeMachine.parse(text)
        }
        moveOldImports()
        reload()
    }

    func machine(id: String) -> CodeMachine? { machines.first { $0.id == id } }

    func entries(_ machine: CodeMachine) -> [CodeEntry] { entriesByMachine[machine.id] ?? [] }

    func entries(_ machine: CodeMachine, of kind: CodeKind) -> [CodeEntry] { entries(machine).filter { $0.kind == kind } }

    func problems(_ machine: CodeMachine) -> [String] { problemsByMachine[machine.id] ?? [] }

    /// Where an imported copy of this file lives on the phone.
    func importedURL(_ machine: CodeMachine, _ kind: CodeKind) -> URL {
        folder.appendingPathComponent(machine.id, isDirectory: true).appendingPathComponent("\(kind.fileName).csv")
    }

    func builtInURL(_ machine: CodeMachine, _ kind: CodeKind) -> URL? {
        bundle.url(forResource: machine.bundleName(kind), withExtension: "csv")
    }

    /// The file in use: the imported copy when there is one, else the one in the app.
    func currentURL(_ machine: CodeMachine, _ kind: CodeKind) -> URL? {
        let imported = importedURL(machine, kind)
        return FileManager.default.fileExists(atPath: imported.path) ? imported : builtInURL(machine, kind)
    }

    /// When the imported copy was saved, or nil when the app's own file is in use.
    func importedDate(_ machine: CodeMachine, _ kind: CodeKind) -> Date? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: importedURL(machine, kind).path)
        return attributes?[.modificationDate] as? Date
    }

    func reload() {
        var byMachine: [String: [CodeEntry]] = [:]
        var problemsByMachine: [String: [String]] = [:]
        for machine in machines {
            var all: [CodeEntry] = []
            var problems: [String] = []
            for kind in machine.kinds {
                guard let url = currentURL(machine, kind), let text = try? String(contentsOf: url, encoding: .utf8) else {
                    problems.append("\(kind.fileName).csv is missing.")
                    continue
                }
                do {
                    all += try CodeReference.entries(kind: kind, csv: text, machine: machine.id)
                } catch {
                    problems.append(String(describing: error))
                }
            }
            byMachine[machine.id] = all
            problemsByMachine[machine.id] = problems
        }
        entriesByMachine = byMachine
        self.problemsByMachine = problemsByMachine
    }

    /// Checks the file, then uses it in place of this machine's file. Returns the number of rows.
    @discardableResult
    func importFile(_ data: Data, machine: CodeMachine, as kind: CodeKind) throws -> Int {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CodeImportError.unreadable
        }
        let rows = try CodeReference.entries(kind: kind, csv: text, machine: machine.id)
        guard !rows.isEmpty else { throw CodeReferenceError.empty(kind) }
        let url = importedURL(machine, kind)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
        reload()
        return rows.count
    }

    /// Goes back to the file that came with the app.
    func restoreBuiltIn(_ machine: CodeMachine, _ kind: CodeKind) {
        try? FileManager.default.removeItem(at: importedURL(machine, kind))
        reload()
    }

    /// Version 1.23 kept one set of files (the Makino's) straight in CodeReference, and favorites without a machine.
    /// Both now belong to the first machine in Machines.csv.
    private func moveOldImports() {
        guard let first = machines.first else { return }
        let fm = FileManager.default
        for kind in CodeKind.allCases {
            let old = folder.appendingPathComponent("\(kind.fileName).csv")
            let new = importedURL(first, kind)
            guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { continue }
            try? fm.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.moveItem(at: old, to: new)
        }
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: CodeFavorites.key), !raw.isEmpty {
            let moved = CodeFavorites.decode(raw).map { $0.contains("/") ? $0 : "\(first.id)/\($0)" }
            defaults.set(CodeFavorites.encode(Set(moved)), forKey: CodeFavorites.key)
        }
    }
}

enum CodeImportError: Error, CustomStringConvertible {
    case unreadable

    var description: String { "The file is not text. Save it from Excel as CSV UTF-8." }
}

/// Starred entries, kept on this phone.
enum CodeFavorites {
    static let key = "codeFavorites"

    static func decode(_ raw: String) -> Set<String> {
        Set(raw.split(separator: "\n").map(String.init))
    }

    static func encode(_ ids: Set<String>) -> String {
        ids.sorted().joined(separator: "\n")
    }
}

// MARK: - Machines

/// CNC > G-Code: the machines from Machines.csv. Tap one to see its codes.
struct GCodeMachinesView: View {
    @ObservedObject private var library = CodeLibrary.shared

    var body: some View {
        List {
            Section {
                ForEach(Array(library.machines.enumerated()), id: \.element.id) { index, machine in
                    NavigationLink {
                        CodesScreen(machine: machine).backLink("G-Code")
                    } label: {
                        HStack(spacing: 12) {
                            MenuIcon(text: Self.iconLetter(machine), color: MenuIcon.palette[index % MenuIcon.palette.count])
                            TitleSubtitle(title: machine.name, subtitle: machine.details)
                        }
                    }
                    .accessibilityIdentifier("machine-\(machine.id)")
                }
            } header: {
                SectionTitle("Machines")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("G-Code")
    }

    /// L for a lathe, the model letters when the name ends in them (Milltronics VM gives V), or the first letter.
    static func iconLetter(_ machine: CodeMachine) -> String {
        if machine.details.lowercased().contains("lathe") { return "L" }
        let words = machine.name.split(separator: " ")
        if words.count > 1, let last = words.last, last.allSatisfy(\.isLetter) {
            return String(last.prefix(1)).uppercased()
        }
        return String(machine.name.prefix(1)).uppercased()
    }
}

// MARK: - List

/// One machine's codes: a tab for each of its files, search, and favorites.
struct CodesScreen: View {
    let machine: CodeMachine
    @ObservedObject private var library = CodeLibrary.shared
    @AppStorage private var kindRaw: String
    @AppStorage("codesShowOtherMachines") private var showOtherMachines = false
    @AppStorage(CodeFavorites.key) private var favoritesRaw = ""
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var opened: CodeEntry?
    @State private var showFiles = false

    init(machine: CodeMachine) {
        self.machine = machine
        _kindRaw = AppStorage(wrappedValue: machine.kinds.first?.rawValue ?? CodeKind.gCode.rawValue, "codesKind.\(machine.id)")
    }

    private var kind: CodeKind {
        let k = CodeKind(rawValue: kindRaw) ?? .gCode
        return machine.kinds.contains(k) ? k : (machine.kinds.first ?? .gCode)
    }
    private var favorites: Set<String> { CodeFavorites.decode(favoritesRaw) }
    private var hasOtherMachineRows: Bool { library.entries(machine).contains { $0.isOtherMachine } }

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Searching looks through every file of this machine; otherwise the picked tab is shown.
    private var shown: [CodeEntry] {
        var list = searching ? library.entries(machine) : library.entries(machine, of: kind)
        if !showOtherMachines { list = list.filter { !$0.isOtherMachine } }
        if favoritesOnly { list = list.filter { favorites.contains($0.id) } }
        return CodeSearch.search(list, query: query)
    }

    var body: some View {
        List {
            if machine.kinds.count > 1 {
                TabsRow(title: "File", selection: $kindRaw, options: machine.kinds.map { ($0.rawValue, $0.tabTitle) }, identifier: "codes-filter")
            }
            let items = shown
            if !library.problems(machine).isEmpty && library.entries(machine).isEmpty {
                ContentUnavailableView("Reference files missing", systemImage: "doc.questionmark",
                                       description: Text(library.problems(machine).joined(separator: "\n")))
            } else if items.isEmpty {
                ContentUnavailableView(favoritesOnly ? "No favorites here" : "No matches",
                                       systemImage: favoritesOnly ? "star" : "magnifyingglass",
                                       description: Text(favoritesOnly ? "Star a code to keep it here. Turn off Favorites only in ⋯ to see every code." : "Try a code like G83 or a word like peck."))
            } else if searching {
                Section {
                    ForEach(items) { row($0) }
                } header: {
                    SectionTitle(items.count == 1 ? "1 code" : "\(items.count) codes")
                }
            } else {
                ForEach(CodeReference.grouped(items)) { section in
                    Section {
                        ForEach(section.entries) { row($0) }
                    } header: {
                        SectionTitle(section.name)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.immediately)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: machine.kinds.contains(.macro) ? machine.kinds.contains(.parameter) ? "Search G43, probe, 1430…" : "Search G43, coolant, probe…" : "Search codes")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle(machine.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MoreMenu(identifier: "codes-options") {
                    Section("Show") {
                        Toggle("Favorites only", isOn: $favoritesOnly)
                            .accessibilityIdentifier("codes-favorites")
                        if hasOtherMachineRows {
                            Toggle("Codes for other machines", isOn: $showOtherMachines)
                        }
                    }
                    Section("Files") {
                        Button {
                            showFiles = true
                        } label: {
                            Label("Import or share CSV files", systemImage: "square.and.arrow.down")
                        }
                    }
                }
            }
        }
        .navigationDestination(item: $opened) { entry in
            CodeDetailView(entry: entry).backLink(machine.name)
        }
        .navigationDestination(isPresented: $showFiles) {
            CodeFilesView(machine: machine).backLink(machine.name)
        }
    }

    private func row(_ entry: CodeEntry) -> some View {
        Button {
            opened = entry
        } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    (Text(entry.code).fontWeight(.bold) + Text(" ") + Text(entry.name))
                        .foregroundStyle(Theme.label)
                        .lineLimit(2)
                    if searching {
                        Text(entry.kind.title)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                if favorites.contains(entry.id) {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.star)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("code-row-\(entry.code)")
    }
}

// MARK: - Detail

struct CodeDetailView: View {
    let entry: CodeEntry
    @ObservedObject private var library = CodeLibrary.shared
    @AppStorage(CodeFavorites.key) private var favoritesRaw = ""
    @State private var opened: CodeEntry?
    @State private var copied: String?

    private var isFavorite: Bool { CodeFavorites.decode(favoritesRaw).contains(entry.id) }

    /// Syntax sits in the first card with the name; Example and Notes get their own cards below the letters.
    private var syntax: CodeField? { entry.details.first { $0.label.lowercased() == "syntax" } }
    private var otherDetails: [CodeField] { entry.details.filter { $0.label.lowercased() != "syntax" } }

    var body: some View {
        List {
            StarTitleRow(title: entry.code, starred: isFavorite, identifier: "code-detail-code", starIdentifier: "code-favorite") {
                var set = CodeFavorites.decode(favoritesRaw)
                if set.contains(entry.id) { set.remove(entry.id) } else { set.insert(entry.id) }
                favoritesRaw = CodeFavorites.encode(set)
            }
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("NAME")
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                    Text(entry.name)
                    if !entry.summary.isEmpty {
                        Text(entry.summary)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                .padding(.vertical, 2)
                if let syntax {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("SYNTAX")
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                        CopyableCode(text: syntax.value, identifier: "copy-\(syntax.label)")
                    }
                    .padding(.vertical, 2)
                }
            } footer: {
                Text(subtitle)
            }

            if !entry.letters.isEmpty {
                Section {
                    ForEach(Array(entry.letters.enumerated()), id: \.offset) { _, letter in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            if !letter.letter.isEmpty {
                                Text(letter.letter)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.blue)
                                    .frame(minWidth: 28, alignment: .leading)
                            }
                            Text(letter.meaning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(Theme.label)
                            if !letter.variable.isEmpty {
                                Text(letter.variable)
                                    .font(.system(.callout, design: .monospaced))
                                    .foregroundStyle(Theme.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("letter-\(letter.letter)")
                    }
                } header: {
                    SectionTitle(lettersTitle)
                }
            }

            ForEach(otherDetails, id: \.self) { field in
                Section {
                    if field.isProgramText {
                        CopyableCode(text: field.value, identifier: "copy-\(field.label)")
                    } else {
                        Text(field.value)
                            .textSelection(.enabled)
                    }
                } header: {
                    SectionTitle(field.label)
                }
            }

            let links = entry.related.compactMap { name in
                CodeSearch.resolve(name, from: entry, in: library.entriesByMachine[entry.machine] ?? []).map { RelatedLink(name: name, target: $0) }
            }
            if !links.isEmpty {
                Section {
                    ForEach(links) { link in
                        let name = link.name
                        let target = link.target
                        Button {
                            opened = target
                        } label: {
                            HStack {
                                Text(target.code)
                                    .font(.system(.body, design: .monospaced).weight(.semibold))
                                Text(target.name)
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("related-\(name)")
                    }
                } header: {
                    SectionTitle("Related")
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .navigationTitle(entry.code)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The big title with its star is the first row, so the bar shows only Back.
            ToolbarItem(placement: .principal) { Text("") }
        }
        .navigationDestination(item: $opened) { target in
            CodeDetailView(entry: target).backLink(entry.code)
        }
    }

    private struct RelatedLink: Identifiable {
        let name: String
        let target: CodeEntry
        var id: String { name + "|" + target.id }
    }

    /// A parameter lists its bits or its axes; every other code lists its letters.
    private var lettersTitle: String {
        if entry.kind == .parameter {
            return entry.letters.contains { $0.letter.hasPrefix("#") } ? "Bits" : "Values"
        }
        return entry.letters.contains { !$0.variable.isEmpty } ? "Letters → macro variable" : "Letters"
    }

    private var subtitle: String {
        [entry.kind.title, entry.group, entry.availability].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - Files

/// Settings > G-Code files: one row per machine.
struct CodeFilesMachinesView: View {
    @ObservedObject private var library = CodeLibrary.shared

    var body: some View {
        Form {
            Section {
                ForEach(library.machines) { machine in
                    NavigationLink {
                        CodeFilesView(machine: machine).backLink("G-Code files")
                    } label: {
                        ValueRow(title: machine.name, value: machine.kinds.count == 1 ? "1 file" : "\(machine.kinds.count) files")
                    }
                    .accessibilityIdentifier("code-files-\(machine.id)")
                }
            } footer: {
                Text("Import, share, or restore each machine's CSV files.")
            }
        }
        .navigationTitle("G-Code files")
    }
}

/// Import, share, or restore each CSV file one machine's codes are read from.
struct CodeFilesView: View {
    let machine: CodeMachine
    @ObservedObject private var library = CodeLibrary.shared
    @State private var importing: CodeKind?
    @State private var share: SharePayload?
    @State private var confirmRestore: CodeKind?
    @State private var message: String?

    @State private var chosen: CodeKind?

    var body: some View {
        Form {
            Section {
                ForEach(machine.kinds) { kind in
                    Button {
                        chosen = kind
                    } label: {
                        HStack {
                            TitleSubtitle(title: fileTitle(kind), subtitle: "\(sourceText(kind)) · \(countText(kind))")
                                .foregroundStyle(Theme.label)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("code-file-\(kind.rawValue)")
                }
            } header: {
                SectionTitle("Files")
            } footer: {
                Text("Tap a file to import, share, or restore the built-in copy.")
            }
            Section {
                Text("Share a file, edit it in Excel, save it as CSV UTF-8, then import it here. Keep the header row. Columns are found by name: Code (Variable in Variables.csv) and Name are needed; Group, Summary, Letters, Availability, Related, and Keywords are used when present; any other column shows as its own section. In Letters, write each letter as \"X: what it does\" and split them with \";\". Add [#2] at the end to show the macro variable it fills, or [=1] in Parameters.csv to show the value set. A file that cannot be read is not used, and the one in use stays.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            } header: {
                SectionTitle("Editing a file")
            }
        }
        .confirmationDialog(chosen.map { fileTitle($0) } ?? "File", isPresented: Binding(
            get: { chosen != nil },
            set: { if !$0 { chosen = nil } }
        ), titleVisibility: .visible, presenting: chosen) { kind in
            Button("Import \(kind.fileName).csv") { importing = kind }
            Button("Share the file in use") {
                if let url = library.currentURL(machine, kind) { share = SharePayload(url: shareCopy(url, kind: kind)) }
            }
            if library.importedDate(machine, kind) != nil {
                Button("Go back to the built-in file", role: .destructive) { confirmRestore = kind }
            }
            Button("Cancel", role: .cancel) {}
        } message: { kind in
            Text("\(sourceText(kind)) · \(countText(kind))")
        }
        .navigationTitle(machine.name)
        .fileImporter(isPresented: Binding(
            get: { importing != nil },
            set: { if !$0 { importing = nil } }
        ), allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            guard let kind = importing else { return }
            load(result, as: kind)
            importing = nil
        }
        .sheet(item: $share) { payload in
            ActivityView(items: [payload.url]) { share = nil }
        }
        .confirmationDialog("Go back to the file that came with the app?", isPresented: Binding(
            get: { confirmRestore != nil },
            set: { if !$0 { confirmRestore = nil } }
        ), titleVisibility: .visible) {
            Button("Use the app's file", role: .destructive) {
                if let kind = confirmRestore { library.restoreBuiltIn(machine, kind) }
                confirmRestore = nil
            }
            Button("Cancel", role: .cancel) { confirmRestore = nil }
        } message: {
            Text("Your imported file is removed from this iPhone. Share it first if you want to keep it.")
        }
        .alert("Code files", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    private func sourceText(_ kind: CodeKind) -> String {
        guard let date = library.importedDate(machine, kind) else { return "Built in" }
        return "Imported \(date.formatted(.dateTime.month(.abbreviated).day()))"
    }

    private func fileTitle(_ kind: CodeKind) -> String {
        switch kind {
        case .gCode: return "G codes"
        case .mCode: return "M codes"
        case .probe: return "Probe codes"
        case .parameter: return "Parameters"
        case .macro, .variable: return kind.title
        }
    }

    private func countText(_ kind: CodeKind) -> String {
        let count = library.entries(machine, of: kind).count
        let word = (kind == .macro || kind == .variable || kind == .parameter) ? "items" : "codes"
        return "\(count) \(word)"
    }

    /// A copy named like the original, so it arrives in Files or mail as GCodes.csv and not as a temp name.
    private func shareCopy(_ url: URL, kind: CodeKind) -> URL {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(kind.fileName).csv")
        try? FileManager.default.removeItem(at: copy)
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            return copy
        } catch {
            return url
        }
    }

    private func load(_ result: Result<URL, Error>, as kind: CodeKind) {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let count = try library.importFile(data, machine: machine, as: kind)
            message = "Imported \(count) rows into \(kind.title)."
        } catch let error as CodeReferenceError {
            message = "Not imported. \(error.description)"
        } catch let error as CodeImportError {
            message = "Not imported. \(error.description)"
        } catch {
            message = "Not imported. The file could not be read."
        }
    }
}
