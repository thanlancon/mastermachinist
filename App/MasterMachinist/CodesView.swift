import SwiftUI
import UIKit
import UniformTypeIdentifiers
import MachinistCore

// MARK: - Data

/// The G code, M code, Macro, and Variables reference. Nothing is typed into the code:
/// every entry comes from the CSV files in the app bundle (App/MasterMachinist/Reference).
@MainActor
final class CodeLibrary: ObservableObject {
    static let shared = CodeLibrary()

    @Published private(set) var entries: [CodeEntry] = []
    @Published private(set) var problems: [String] = []

    private let bundle: Bundle
    private let folder: URL

    init(bundle: Bundle = .main, folder: URL? = nil) {
        self.bundle = bundle
        self.folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CodeReference", isDirectory: true)
        reload()
    }

    func entries(of kind: CodeKind) -> [CodeEntry] { entries.filter { $0.kind == kind } }

    /// Where an imported copy of this file lives on the phone.
    func importedURL(_ kind: CodeKind) -> URL { folder.appendingPathComponent("\(kind.fileName).csv") }

    func builtInURL(_ kind: CodeKind) -> URL? { bundle.url(forResource: kind.fileName, withExtension: "csv") }

    /// The file in use: the imported copy when there is one, else the one in the app.
    func currentURL(_ kind: CodeKind) -> URL? {
        let imported = importedURL(kind)
        return FileManager.default.fileExists(atPath: imported.path) ? imported : builtInURL(kind)
    }

    /// When the imported copy was saved, or nil when the app's own file is in use.
    func importedDate(_ kind: CodeKind) -> Date? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: importedURL(kind).path)
        return attributes?[.modificationDate] as? Date
    }

    func reload() {
        var all: [CodeEntry] = []
        var problems: [String] = []
        for kind in CodeKind.allCases {
            guard let url = currentURL(kind), let text = try? String(contentsOf: url, encoding: .utf8) else {
                problems.append("\(kind.fileName).csv is missing.")
                continue
            }
            do {
                all += try CodeReference.entries(kind: kind, csv: text)
            } catch {
                problems.append(String(describing: error))
            }
        }
        entries = all
        self.problems = problems
    }

    /// Checks the file, then uses it in place of this kind's file. Returns the number of rows.
    @discardableResult
    func importFile(_ data: Data, as kind: CodeKind) throws -> Int {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CodeImportError.unreadable
        }
        let rows = try CodeReference.entries(kind: kind, csv: text)
        guard !rows.isEmpty else { throw CodeReferenceError.empty(kind) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: importedURL(kind), options: .atomic)
        reload()
        return rows.count
    }

    /// Goes back to the file that came with the app.
    func restoreBuiltIn(_ kind: CodeKind) {
        try? FileManager.default.removeItem(at: importedURL(kind))
        reload()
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

enum CodeFilter: String, CaseIterable, Identifiable {
    case all, gCode, mCode, macro, variable

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .gCode: return "G"
        case .mCode: return "M"
        case .macro: return "Macro"
        case .variable: return "#Var"
        }
    }

    var kind: CodeKind? {
        switch self {
        case .all: return nil
        case .gCode: return .gCode
        case .mCode: return .mCode
        case .macro: return .macro
        case .variable: return .variable
        }
    }
}

// MARK: - List

struct CodesScreen: View {
    @ObservedObject private var library = CodeLibrary.shared
    @AppStorage("codesFilter") private var filterRaw = CodeFilter.gCode.rawValue
    @AppStorage("codesShowOtherMachines") private var showOtherMachines = false
    @AppStorage(CodeFavorites.key) private var favoritesRaw = ""
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var opened: CodeEntry?
    @State private var showFiles = false

    private var filter: CodeFilter { CodeFilter(rawValue: filterRaw) ?? .gCode }
    private var favorites: Set<String> { CodeFavorites.decode(favoritesRaw) }

    private var shown: [CodeEntry] {
        var list = library.entries
        if let kind = filter.kind { list = list.filter { $0.kind == kind } }
        if !showOtherMachines { list = list.filter { !$0.isOtherMachine } }
        if favoritesOnly { list = list.filter { favorites.contains($0.id) } }
        return CodeSearch.search(list, query: query)
    }

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Reference", selection: $filterRaw) {
                ForEach(CodeFilter.allCases) { f in
                    Text(f.title).tag(f.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("codes-filter")
            .padding(.horizontal, 16)

            searchField
                .padding(.horizontal, 16)

            HStack(spacing: 8) {
                chip("Favorites", systemImage: "star", selected: favoritesOnly) { favoritesOnly.toggle() }
                    .accessibilityIdentifier("codes-favorites")
                Spacer()
                Text("\(shown.count) shown")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 16)

            list
        }
        .padding(.top, 8)
        .background(Theme.background)
        .navigationTitle("Codes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Show codes for other machines", isOn: $showOtherMachines)
                    Button {
                        showFiles = true
                    } label: {
                        Label("Import or share CSV files", systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
                .accessibilityLabel("Filter options")
                .accessibilityIdentifier("codes-options")
            }
        }
        .navigationDestination(item: $opened) { entry in
            CodeDetailView(entry: entry)
        }
        .navigationDestination(isPresented: $showFiles) {
            CodeFilesView()
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.secondary)
            TextField("Search M6, peck, #5221, cutter comp", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("codes-search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.searchFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var list: some View {
        let items = shown
        if !library.problems.isEmpty && library.entries.isEmpty {
            ContentUnavailableView("Reference files missing", systemImage: "doc.questionmark",
                                   description: Text(library.problems.joined(separator: "\n")))
        } else if items.isEmpty {
            ContentUnavailableView(favoritesOnly ? "No favorites here" : "No matches",
                                   systemImage: favoritesOnly ? "star" : "magnifyingglass",
                                   description: Text(favoritesOnly ? "Star a code to keep it here." : "Try a code like G83 or a word like peck."))
        } else {
            List {
                if searching {
                    ForEach(items) { row($0) }
                } else {
                    ForEach(CodeReference.grouped(items)) { section in
                        Section(section.name) {
                            ForEach(section.entries) { row($0) }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func row(_ entry: CodeEntry) -> some View {
        Button {
            opened = entry
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(entry.code)
                    .font(.system(.body, design: .monospaced).weight(.bold))
                    .foregroundStyle(Theme.blue)
                    .frame(minWidth: 64, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(entry.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.label)
                        if favorites.contains(entry.id) {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(Theme.star)
                        }
                    }
                    if !entry.summary.isEmpty {
                        Text(entry.summary)
                            .font(.caption)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(2)
                    }
                    if filter == .all || searching {
                        Text(entry.kind.title)
                            .font(.caption2)
                            .foregroundStyle(Theme.tertiary)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("code-row-\(entry.code)")
    }

    private func chip(_ title: String, systemImage: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: selected ? "\(systemImage).fill" : systemImage)
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(selected ? Color.white : Theme.blue)
            .background(Capsule().fill(selected ? Theme.blue : Theme.blue.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.code)
                        .font(.system(.largeTitle, design: .monospaced).weight(.bold))
                        .foregroundStyle(Theme.blue)
                        .accessibilityIdentifier("code-detail-code")
                    Text(entry.name)
                        .font(.title3.weight(.semibold))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                    if !entry.summary.isEmpty {
                        Text(entry.summary)
                            .font(.body)
                            .padding(.top, 4)
                    }
                }
                .padding(.vertical, 4)
            }

            ForEach(entry.details, id: \.self) { field in
                Section(field.label) {
                    if field.isProgramText {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(field.value)
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                            Button {
                                UIPasteboard.general.string = field.value
                                copied = field.label
                            } label: {
                                Label(copied == field.label ? "Copied" : "Copy", systemImage: copied == field.label ? "checkmark" : "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("copy-\(field.label)")
                        }
                    } else {
                        Text(field.value)
                            .textSelection(.enabled)
                    }
                }
            }

            let links = entry.related.compactMap { name in
                CodeSearch.resolve(name, from: entry, in: library.entries).map { RelatedLink(name: name, target: $0) }
            }
            if !links.isEmpty {
                Section("Related") {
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
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(entry.code)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { target in
            CodeDetailView(entry: target)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    var set = CodeFavorites.decode(favoritesRaw)
                    if set.contains(entry.id) { set.remove(entry.id) } else { set.insert(entry.id) }
                    favoritesRaw = CodeFavorites.encode(set)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .foregroundStyle(isFavorite ? Theme.star : Theme.blue)
                }
                .accessibilityLabel(isFavorite ? "Remove favorite" : "Add favorite")
                .accessibilityIdentifier("code-favorite")
            }
        }
    }

    private struct RelatedLink: Identifiable {
        let name: String
        let target: CodeEntry
        var id: String { name + "|" + target.id }
    }

    private var subtitle: String {
        [entry.kind.title, entry.group, entry.availability].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - Files

/// Import, share, or restore each of the four CSV files the Codes reference reads.
struct CodeFilesView: View {
    @ObservedObject private var library = CodeLibrary.shared
    @State private var importing: CodeKind?
    @State private var share: SharePayload?
    @State private var confirmRestore: CodeKind?
    @State private var message: String?

    var body: some View {
        Form {
            ForEach(CodeKind.allCases) { kind in
                Section {
                    LabeledContent("Rows", value: "\(library.entries(of: kind).count)")
                    LabeledContent("In use", value: sourceText(kind))
                        .accessibilityIdentifier("code-file-source-\(kind.rawValue)")
                    Button {
                        importing = kind
                    } label: {
                        Label("Import \(kind.fileName).csv", systemImage: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("code-file-import-\(kind.rawValue)")
                    Button {
                        if let url = library.currentURL(kind) { share = SharePayload(url: shareCopy(url, kind: kind)) }
                    } label: {
                        Label("Share the file in use", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("code-file-share-\(kind.rawValue)")
                    if library.importedDate(kind) != nil {
                        Button(role: .destructive) {
                            confirmRestore = kind
                        } label: {
                            Label("Go back to the app's file", systemImage: "arrow.uturn.backward")
                        }
                        .accessibilityIdentifier("code-file-restore-\(kind.rawValue)")
                    }
                } header: {
                    Text(kind.title)
                }
            }
            Section {
                Text("Share a file, edit it in Excel, save it as CSV UTF-8, then import it here. Keep the header row. Columns are found by name: Code (Variable in Variables.csv) and Name are needed; Group, Summary, Availability, Related, and Keywords are used when present; any other column shows as its own section. A file that cannot be read is not used, and the one in use stays.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Code CSV files")
        .navigationBarTitleDisplayMode(.inline)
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
                if let kind = confirmRestore { library.restoreBuiltIn(kind) }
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
        guard let date = library.importedDate(kind) else { return "App's file" }
        return "Imported \(date.formatted(date: .abbreviated, time: .shortened))"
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
            let count = try library.importFile(data, as: kind)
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
