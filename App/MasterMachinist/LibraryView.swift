import SwiftUI
import SwiftData
import MachinistCore

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all
    case tap
    case drill
    case endMill

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .tap: return "Tap"
        case .drill: return "Drill"
        case .endMill: return "End Mill"
        }
    }

    var kind: ToolKind? {
        switch self {
        case .all: return nil
        case .tap: return .tap
        case .drill: return .drill
        case .endMill: return .endMill
        }
    }
}

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var filter: LibraryFilter = .tap
    @Published var query = ""
    @Published var favoritesOnly = false

    func visible(_ tools: [SDTool], sort: LibrarySort) -> [SDTool] {
        tools
            .map { (tool: $0, snapshot: $0.snapshot()) }
            .filter { item in
                (filter.kind == nil || item.tool.kind == filter.kind)
                    && (!favoritesOnly || item.tool.isFavorite)
                    && LibraryText.matches(item.snapshot, query: query)
            }
            .sorted { LibraryText.inOrder($0.snapshot, $1.snapshot, by: sort) }
            .map(\.tool)
    }

    func heading(count: Int) -> String {
        let word: String
        switch filter {
        case .all: word = count == 1 ? "TOOL" : "TOOLS"
        case .tap: word = count == 1 ? "TAP" : "TAPS"
        case .drill: word = count == 1 ? "DRILL" : "DRILLS"
        case .endMill: word = count == 1 ? "END MILL" : "END MILLS"
        }
        return "\(count) \(word)"
    }

    var emptyTitle: String {
        if favoritesOnly {
            return filter == .all ? "No favorite tools" : "No favorite \(filter.title.lowercased())s"
        }
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { return "No matches" }
        switch filter {
        case .all: return "No tools yet"
        case .tap: return "No taps yet"
        case .drill: return "No drills yet"
        case .endMill: return "No end mills yet"
        }
    }

    var allChipTitle: String {
        filter == .all ? "All tools" : "All \(filter.title.lowercased())s"
    }
}

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SDTool.name) private var tools: [SDTool]
    @Query private var preferences: [SDPreference]
    @StateObject private var model = LibraryViewModel()
    @State private var creating = false
    @State private var openTool: OpenTool?
    @State private var pendingDelete: SDTool?
    @AppStorage("librarySort") private var sortRaw = LibrarySort.name.rawValue

    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .name }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Tool type", selection: $model.filter) {
                    ForEach(LibraryFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("library-filter")
                .padding(.horizontal, 16)

                searchField
                    .padding(.horizontal, 16)

                filterChips
                    .padding(.horizontal, 16)

                toolList
            }
            .background(Theme.background)
            .navigationTitle("MasterMachinist")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort by", selection: $sortRaw) {
                            ForEach(LibrarySort.allCases) { option in
                                Text(option.title).tag(option.rawValue)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                    .accessibilityIdentifier("library-sort")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        creating = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add tool")
                    .accessibilityIdentifier("add-tool")
                }
            }
            .sheet(isPresented: $creating) {
                ToolEditorView(existing: nil, defaultUnit: preferences.first?.defaultUnit ?? .inch, initialKind: model.filter.kind ?? .tap) { id in
                    openTool = OpenTool(id: id)
                }
            }
            .navigationDestination(item: $openTool) { item in
                ToolDetailView(toolID: item.id)
            }
            .task {
                _ = LibraryController.preference(in: context)
                FeedsStore.shared.absorbManufacturers(tools.map(\.maker))
            }
        }
    }

    private var shown: [SDTool] { model.visible(tools, sort: sort) }

    private var defaultUnit: UnitSystem { preferences.first?.defaultUnit ?? .inch }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.secondary)
            TextField("Search tools, sizes, materials", text: $model.query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !model.query.isEmpty {
                Button {
                    model.query = ""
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

    private var filterChips: some View {
        HStack(spacing: 8) {
            chip(title: "Favorites", systemImage: "star", selected: model.favoritesOnly) {
                model.favoritesOnly.toggle()
            }
            chip(title: model.allChipTitle, systemImage: nil, selected: !model.favoritesOnly) {
                model.favoritesOnly = false
            }
            Spacer()
        }
    }

    private func chip(title: String, systemImage: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? Theme.blue : Theme.searchFill, in: Capsule())
            .foregroundStyle(selected ? Color.white : Theme.label)
        }
        .buttonStyle(.plain)
    }

    private var toolList: some View {
        List {
            if let preference = preferences.first, !preference.dismissedBackupHint, !tools.isEmpty {
                Section {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "internaldrive")
                            .foregroundStyle(Theme.blue)
                        Text(ShopCopy.backupHint)
                            .font(.subheadline)
                        Spacer()
                        Button("OK") {
                            preference.dismissedBackupHint = true
                            context.saveOrReport()
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
            }

            Section {
                if shown.isEmpty {
                    ContentUnavailableView {
                        Label(model.emptyTitle, systemImage: "tray")
                    } description: {
                        Text(model.query.isEmpty && !model.favoritesOnly
                             ? "Add a tool, then add the materials you cut with it. Speeds and feeds fill in from the Materials list."
                             : "Try another name, size, or material.")
                    }
                } else {
                    ForEach(shown) { tool in
                        NavigationLink {
                            ToolDetailView(toolID: tool.id)
                        } label: {
                            toolRow(tool)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                pendingDelete = tool
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            Button {
                                if let id = LibraryController.duplicate(tool, in: context) {
                                    openTool = OpenTool(id: id)
                                }
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                            .tint(Theme.blue)
                        }
                        .contextMenu {
                            Button {
                                tool.isFavorite.toggle()
                                context.saveOrReport()
                            } label: {
                                Label(tool.isFavorite ? "Unfavorite" : "Favorite", systemImage: "star")
                            }
                            Button {
                                if let id = LibraryController.duplicate(tool, in: context) {
                                    openTool = OpenTool(id: id)
                                }
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                            Button(role: .destructive) {
                                pendingDelete = tool
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("\(model.heading(count: shown.count)) · BY \(sort.title.uppercased())")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .confirmationDialog("Delete this tool?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let tool = pendingDelete {
                    LibraryController.delete(tool, in: context)
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This removes the tool and its materials from this iPhone.")
        }
    }

    private func toolRow(_ tool: SDTool) -> some View {
        HStack(spacing: 8) {
            Button {
                tool.isFavorite.toggle()
                context.saveOrReport()
            } label: {
                Image(systemName: tool.isFavorite ? "star.fill" : "star")
                    .foregroundStyle(tool.isFavorite ? Theme.star : Theme.tertiary)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(tool.isFavorite ? "Unfavorite" : "Favorite")

            VStack(alignment: .leading, spacing: 2) {
                Text(tool.name.isEmpty ? "Untitled" : tool.name)
                    .font(.headline)
                Text(LibraryText.subtitle(for: tool.snapshot(), unit: tool.unitOverride ?? defaultUnit, locale: .current))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
