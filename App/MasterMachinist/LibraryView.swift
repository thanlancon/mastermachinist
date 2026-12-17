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
    @Published var filter: LibraryFilter = .all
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

    /// The one in | mm choice for the whole app.
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue
    private var appUnit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }

    var body: some View {
        toolList
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search tools, sizes, materials")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("My Tools")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    MoreMenu(identifier: "library-more") {
                        Section("Sort by") {
                            Picker("Sort by", selection: $sortRaw) {
                                ForEach(LibrarySort.allCases) { option in
                                    Text(option.title).tag(option.rawValue)
                                }
                            }
                            .pickerStyle(.inline)
                            .labelsHidden()
                        }
                        Section("Show") {
                            Toggle("Favorites only", isOn: $model.favoritesOnly)
                        }
                    }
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
                ToolEditorView(existing: nil, defaultUnit: appUnit, initialKind: model.filter.kind ?? .endMill) { id in
                    openTool = OpenTool(id: id)
                }
            }
            .navigationDestination(item: $openTool) { item in
                ToolDetailView(toolID: item.id).backLink("My Tools")
            }
            .task {
                _ = LibraryController.preference(in: context)
                FeedsStore.shared.absorbManufacturers(tools.map(\.maker))
            }
    }

    private var shown: [SDTool] { model.visible(tools, sort: sort) }

    private var toolList: some View {
        List {
            TabsRow(title: "Tool type", selection: $model.filter, options: LibraryFilter.allCases.map { ($0, $0.title) }, identifier: "library-filter")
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
                            ToolDetailView(toolID: tool.id).backLink("My Tools")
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
                SectionTitle(model.favoritesOnly ? "\(model.heading(count: shown.count)) · FAVORITES" : model.heading(count: shown.count))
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
        TitleSubtitle(
            title: (tool.isFavorite ? "★ " : "") + (tool.name.isEmpty ? "Untitled" : tool.name),
            subtitle: LibraryText.subtitle(for: tool.snapshot(), unit: appUnit, locale: .current)
        )
    }
}
