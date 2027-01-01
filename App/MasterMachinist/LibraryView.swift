import SwiftUI
import SwiftData
import MachinistCore

@MainActor
final class LibraryViewModel: ObservableObject {
    /// Nil shows every type for the machine.
    @Published var type: ToolType?
    @Published var maker = ManufacturerFilter.all
    @Published var query = ""
    @Published var favoritesOnly = false

    func visible(_ tools: [SDTool], machine: ToolMachine, sort: LibrarySort) -> [SDTool] {
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        return tools
            .map { (tool: $0, snapshot: $0.snapshot()) }
            .filter { item in
                // A search looks through both machines, so a tool is never hidden by the Mill ⇄ Lathe button.
                (searching || item.tool.toolType.machine == machine)
                    && (type == nil || item.tool.toolType == type)
                    && maker.matches(item.tool.maker)
                    && (!favoritesOnly || item.tool.isFavorite)
                    && LibraryText.matches(item.snapshot, query: query)
            }
            .sorted { LibraryText.inOrder($0.snapshot, $1.snapshot, by: sort) }
            .map(\.tool)
    }

    /// The tools in sections by type, in the NX list order.
    func sections(_ tools: [SDTool]) -> [(ToolType, [SDTool])] {
        ToolType.allCases.compactMap { type in
            let items = tools.filter { $0.toolType == type }
            return items.isEmpty ? nil : (type, items)
        }
    }

    func emptyTitle(machine: ToolMachine) -> String {
        if favoritesOnly { return "No favorite tools" }
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { return "No matches" }
        switch maker {
        case .all: break
        case .unnamed: return "No tools without a manufacturer"
        case .named(let name): return "No \(name) \((type?.sectionTitle ?? "\(machine.title) tools").lowercased())"
        }
        if let type { return "No \(type.sectionTitle.lowercased()) yet" }
        return "No \(machine.title.lowercased()) tools yet"
    }

    func typeTitle(machine: ToolMachine) -> String {
        type?.title ?? "All \(machine.title.lowercased()) tools"
    }
}

/// My Tools: one row with the Machine type button (Mill ⇄ Lathe) and the Tool type and Manufacturer drop-downs,
/// then the tools in sections by type, one short row each with its icon and T number.
struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SDTool.name) private var tools: [SDTool]
    @StateObject private var model = LibraryViewModel()
    @State private var choosingType = false
    @State private var pickedType: ToolType?
    @State private var creatingType: ToolType?
    @State private var openTool: OpenTool?
    @State private var pendingDelete: SDTool?
    @State private var importing = false
    @State private var exporting = false
    @AppStorage("librarySort") private var sortRaw = LibrarySort.name.rawValue
    @AppStorage("libraryMachine") private var machineRaw = ToolMachine.mill.rawValue

    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .name }
    private var machine: ToolMachine { ToolMachine(rawValue: machineRaw) ?? .mill }

    /// The one in | mm choice for the whole app.
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue
    private var appUnit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }

    var body: some View {
        toolList
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search tools, sizes, T numbers")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("My Tools")
            .navigationBarTitleDisplayMode(.inline)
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
                        Section("Files") {
                            TransferMenuItems(noun: "tools", importing: $importing, exporting: $exporting)
                        }
                    }
                    Button {
                        choosingType = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add tool")
                    .accessibilityIdentifier("add-tool")
                }
            }
            .sheet(isPresented: $choosingType, onDismiss: {
                if let pickedType {
                    creatingType = pickedType
                    self.pickedType = nil
                }
            }) {
                ToolTypePickerView(title: "New tool", start: model.type?.machine ?? machine, selected: model.type) { type in
                    pickedType = type
                    choosingType = false
                }
            }
            .sheet(item: $creatingType) { type in
                ToolEditorView(existing: nil, defaultUnit: appUnit, initialType: type) { id in
                    openTool = OpenTool(id: id)
                }
            }
            .dataTransfer(.tools, importing: $importing, exporting: $exporting)
            .navigationDestination(item: $openTool) { item in
                ToolDetailView(toolID: item.id).backLink("My Tools")
            }
            .task {
                _ = LibraryController.preference(in: context)
                FeedsStore.shared.absorbManufacturers(tools.map(\.maker))
            }
    }

    private var shown: [SDTool] { model.visible(tools, machine: machine, sort: sort) }

    private var topRow: some View {
        Section {
            HStack(spacing: 6) {
                Button {
                    machineRaw = machine.other.rawValue
                    if let type = model.type, type.machine != machine { model.type = nil }
                } label: {
                    TopLabel(caption: "Machine type", value: "\(machine.title) ⇄")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("library-machine")
                .accessibilityValue(machine.title)
                Menu {
                    Button {
                        model.type = nil
                    } label: {
                        if model.type == nil { Label("All \(machine.title.lowercased()) tools", systemImage: "checkmark") } else { Text("All \(machine.title.lowercased()) tools") }
                    }
                    ForEach(ToolGroup.groups(for: machine)) { group in
                        Section(group.title) {
                            ForEach(ToolType.types(in: group)) { type in
                                Button {
                                    model.type = type
                                } label: {
                                    let count = tools.filter { $0.toolType == type && model.maker.matches($0.maker) }.count
                                    let title = count > 0 ? "\(type.title) (\(count))" : type.title
                                    if model.type == type { Label(title, systemImage: "checkmark") } else { Text(title) }
                                }
                            }
                        }
                    }
                } label: {
                    TopLabel(caption: "Tool type", value: "\(model.typeTitle(machine: machine)) ▾", fill: true)
                }
                .accessibilityIdentifier("library-type")
                makerMenu
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(8)
    }

    /// Lists the manufacturers on this machine's tools. The numbers follow the Tool type drop-down.
    private var makerMenu: some View {
        let onMachine = tools.filter { $0.toolType.machine == machine }
        let counted = onMachine.filter { model.type == nil || $0.toolType == model.type }
        return Menu {
            Picker("Manufacturer", selection: $model.maker) {
                Text("All manufacturers").tag(ManufacturerFilter.all)
                ForEach(ManufacturerFilter.choices(for: onMachine.map(\.maker), current: model.maker), id: \.self) { choice in
                    Text("\(choice.title) (\(counted.filter { choice.matches($0.maker) }.count))").tag(choice)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            TopLabel(caption: "Manufacturer", value: "\(model.maker.title) ▾", fill: true)
        }
        .accessibilityIdentifier("library-maker")
        .accessibilityValue(model.maker.title)
    }

    private var toolList: some View {
        let list = shown
        return List {
            topRow
            if list.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label(model.emptyTitle(machine: machine), systemImage: "tray")
                    } description: {
                        Text(model.maker != .all
                             ? "The Manufacturer filter is on and nothing matches."
                             : model.query.isEmpty && !model.favoritesOnly
                             ? "Tap + to add a tool, then add the materials you cut with it. Speeds and feeds fill in from the Materials list."
                             : "Try another name, size, or T number.")
                    } actions: {
                        if model.maker != .all {
                            Button("Show all manufacturers") { model.maker = .all }
                                .accessibilityIdentifier("library-all-makers")
                        }
                    }
                }
            } else {
                ForEach(model.sections(list), id: \.0) { type, items in
                    Section {
                        ForEach(items) { tool in
                            NavigationLink {
                                ToolDetailView(toolID: tool.id).backLink("My Tools")
                            } label: {
                                toolRow(tool)
                            }
                            .listRowInsets(EdgeInsets(top: 3, leading: 12, bottom: 3, trailing: 14))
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
                    } header: {
                        HStack {
                            SectionTitle(type.sectionTitle)
                            Spacer()
                            Text("\(items.count)").font(.footnote).foregroundStyle(Theme.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(10)
        .environment(\.defaultMinListRowHeight, 38)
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
        HStack(spacing: 9) {
            ToolIcon(type: tool.toolType, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(tool.name.isEmpty ? "Untitled" : tool.name)
                        .font(.subheadline)
                        .lineLimit(1)
                    if tool.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(Theme.star)
                            .accessibilityLabel("Favorite")
                    }
                }
                Text(LibraryText.subtitle(for: tool.snapshot(), unit: appUnit, locale: .current))
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if !tool.toolNumber.isEmpty {
                Text("T\(tool.toolNumber)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Theme.searchFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
    }
}

/// A small white button with a gray caption above a blue value, as on Speed & Feed.
struct TopLabel: View {
    let caption: String
    let value: String
    var fill = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(caption).font(.caption2).foregroundStyle(Theme.secondary)
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue).lineLimit(1)
                // Long names shrink a little, then lose their middle, so the arrow always shows.
                .minimumScaleFactor(0.8)
                .truncationMode(.middle)
        }
        .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// The sheet of tool type icons, in the NX groups. The Machine type button flips between mill and lathe types.
struct ToolTypePickerView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var machine: ToolMachine
    var selected: ToolType?
    let onPick: (ToolType) -> Void

    init(title: String, start: ToolMachine, selected: ToolType? = nil, onPick: @escaping (ToolType) -> Void) {
        self.title = title
        _machine = State(initialValue: start)
        self.selected = selected
        self.onPick = onPick
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        machine = machine.other
                    } label: {
                        TopLabel(caption: "Machine type", value: "\(machine.title) ⇄")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("new-type-machine")
                    ForEach(ToolGroup.groups(for: machine)) { group in
                        SectionTitle(group.title)
                            .padding(.leading, 6)
                            .padding(.top, 4)
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(ToolType.types(in: group)) { type in
                                Button {
                                    onPick(type)
                                } label: {
                                    VStack(spacing: 3) {
                                        ToolIcon(type: type, size: 30)
                                        Text(type.title)
                                            .font(.caption2)
                                            .foregroundStyle(Theme.label)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.center)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 62)
                                    .padding(.vertical, 4)
                                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(Theme.blue, lineWidth: selected == type ? 2 : 0)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(type.title)
                                .accessibilityIdentifier("new-type-\(type.rawValue)")
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
