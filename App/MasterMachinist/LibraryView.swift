import SwiftUI
import SwiftData
import MachinistCore

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var kind: ToolKind = .tap
    @Published var query = ""
    @Published var favoritesOnly = false

    func visible(_ tools: [SDTool]) -> [SDTool] {
        tools.filter { tool in
            tool.kind == kind
                && (!favoritesOnly || tool.isFavorite)
                && LibraryText.matches(tool.snapshot(), query: query)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var countTitle: String {
        switch kind {
        case .tap: return "TAPS"
        case .drill: return "DRILLS"
        case .endMill: return "END MILLS"
        }
    }

    var emptyTitle: String {
        if favoritesOnly { return "No favorite \(kind.title.lowercased())s" }
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { return "No matches" }
        switch kind {
        case .tap: return "No taps yet"
        case .drill: return "No drills yet"
        case .endMill: return "No end mills yet"
        }
    }
}

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SDTool.name) private var tools: [SDTool]
    @Query private var preferences: [SDPreference]
    @StateObject private var model = LibraryViewModel()
    @State private var creating = false
    @State private var openTool: OpenTool?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Tool type", selection: $model.kind) {
                    ForEach(ToolKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        creating = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add tool")
                }
            }
            .sheet(isPresented: $creating) {
                ToolEditorView(existing: nil, defaultUnit: preferences.first?.defaultUnit ?? .inch, initialKind: model.kind) { id in
                    openTool = OpenTool(id: id)
                }
            }
            .navigationDestination(item: $openTool) { item in
                ToolDetailView(toolID: item.id)
            }
            .task {
                _ = LibraryController.preference(in: context)
            }
        }
    }

    private var shown: [SDTool] { model.visible(tools) }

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
            chip(title: "All \(model.kind.title.lowercased())s", systemImage: nil, selected: !model.favoritesOnly) {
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
            if model.kind == .tap && model.query.isEmpty {
                NavigationLink {
                    ChartScreen()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "tablecells")
                            .font(.title3)
                            .foregroundStyle(Theme.blue)
                            .frame(width: 36, height: 36)
                            .background(Theme.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tap drill chart")
                                .font(.headline)
                            Text("UNC, UNF, and metric · cut & form")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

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
                            try? context.save()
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
                             ? "Add a tool, then record the speeds you have already proven. \(ShopCopy.noRecommendedSpeeds)"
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
                                LibraryController.delete(tool, in: context)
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
                                try? context.save()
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
                                LibraryController.delete(tool, in: context)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("\(shown.count) \(model.countTitle)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .listStyle(.insetGrouped)
    }

    private func toolRow(_ tool: SDTool) -> some View {
        HStack(spacing: 8) {
            Button {
                tool.isFavorite.toggle()
                try? context.save()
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
                Text(LibraryText.subtitle(for: tool.snapshot()))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
