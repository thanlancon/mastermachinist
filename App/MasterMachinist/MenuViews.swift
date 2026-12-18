import SwiftUI
import SwiftData
import MachinistCore

/// A small rounded square with a symbol or a letter, used on the Library, CNC, and G-Code lists.
struct MenuIcon: View {
    var symbol: String?
    var text: String?
    var color: Color

    static let palette: [Color] = [Theme.blue, .orange, .green, .purple, .pink, .indigo]

    init(symbol: String, color: Color) {
        self.symbol = symbol
        self.color = color
    }

    init(text: String, color: Color) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Group {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
            } else {
                Text(text ?? "")
                    .font(.system(size: 16, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .frame(width: 30, height: 30)
        .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// One row on a menu list: icon, title, and an optional count on the right.
struct MenuRow: View {
    let title: String
    let symbol: String
    let color: Color
    var count: Int?

    var body: some View {
        HStack(spacing: 12) {
            MenuIcon(symbol: symbol, color: color)
            Text(title)
            Spacer()
            if let count {
                Text("\(count)")
                    .foregroundStyle(Theme.secondary)
            }
        }
    }
}

// MARK: - Library

/// The screens the Library list opens.
enum LibraryRoute: String, Hashable, CaseIterable {
    case tools, materials, machines, tapChart, drillChart, nxShortcuts
}

/// The Library tab: My shop (My Tools, Materials, Machines), Charts (Tap, Drill), and CAD / CAM (NX Shortcuts).
struct LibraryHomeView: View {
    @Query private var tools: [SDTool]
    @ObservedObject private var store = FeedsStore.shared
    @ObservedObject private var nx = NXShortcutStore.shared
    @State private var path: [LibraryRoute]
    @State private var query = ""
    @State private var chartRow: TapChartRow?
    @State private var shortcut: NXShortcut?
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue

    init(opensOnChart: Bool = false) {
        _path = State(initialValue: opensOnChart ? [.tapChart] : [])
    }

    private var unit: UnitSystem { UnitSystem(rawValue: unitRaw) ?? .inch }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if searching {
                    LibrarySearchResults(query: query, tools: tools, unit: unit, openChartRow: { chartRow = $0 }, openShortcut: { shortcut = $0 })
                } else {
                    Section {
                        link(.tools, "My Tools", "wrench.and.screwdriver.fill", Theme.blue, count: tools.count)
                        link(.materials, "Materials", "cube.fill", .green, count: store.book.materials.count)
                        link(.machines, "Machines", "gearshape.fill", .orange, count: store.bench.machines.count)
                    } header: {
                        SectionTitle("My shop")
                    }
                    Section {
                        link(.tapChart, "Tap Chart", "tablecells", .indigo)
                        link(.drillChart, "Drill Chart", "ruler", .pink)
                    } header: {
                        SectionTitle("Charts")
                    }
                    Section {
                        link(.nxShortcuts, "NX Shortcuts", "keyboard", .cyan, count: nx.shortcuts.count)
                    } header: {
                        SectionTitle("CAD / CAM")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search everything")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("Library")
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .tools: LibraryView().backLink("Library")
                case .materials: LibraryMaterialsScreen().backLink("Library")
                case .machines: LibraryMachinesScreen().backLink("Library")
                case .tapChart: ChartScreen().backLink("Library")
                case .drillChart: DrillChartScreen().backLink("Library")
                case .nxShortcuts: NXShortcutsView().backLink("Library")
                }
            }
            .sheet(item: $chartRow) { row in
                TapChartDetailView(row: row)
            }
            .sheet(item: $shortcut) { shortcut in
                NXShortcutEditor(original: shortcut, isNew: false)
            }
        }
    }

    private func link(_ route: LibraryRoute, _ title: String, _ symbol: String, _ color: Color, count: Int? = nil) -> some View {
        NavigationLink(value: route) {
            MenuRow(title: title, symbol: symbol, color: color, count: count)
        }
        .accessibilityIdentifier("library-\(route.rawValue)")
    }
}

/// What the Library search bar finds: tools, materials, machines, tap chart threads, drill sizes, and NX shortcuts.
struct LibrarySearchResults: View {
    let query: String
    let tools: [SDTool]
    let unit: UnitSystem
    let openChartRow: (TapChartRow) -> Void
    @ObservedObject private var store = FeedsStore.shared
    let openShortcut: (NXShortcut) -> Void
    @ObservedObject private var nx = NXShortcutStore.shared

    private var needle: String { LibraryText.normalize(query.trimmingCharacters(in: .whitespaces)) }

    private var foundTools: [SDTool] {
        tools.filter { LibraryText.matches($0.snapshot(), query: query) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var foundMaterials: [CutMaterial] {
        store.book.materials.filter { LibraryText.normalize($0.values.name + " " + $0.values.group).contains(needle) }
    }

    private var foundMachines: [MachineProfile] {
        store.bench.machines.filter { LibraryText.normalize($0.name + " " + $0.type.title + " " + $0.spindleTaper).contains(needle) }
    }

    private var foundThreads: [TapChartRow] {
        Array(TapChart.rows.filter { row in
            LibraryText.normalize(row.designation + " " + row.drills.both.map(\.drill.name).joined(separator: " ")).contains(needle)
        }.prefix(20))
    }

    private var foundDrills: [DrillSize] {
        let all = DrillSizeChart.rows([.number, .letter, .fraction, .metric])
        return Array(DrillSizeChart.search(all, query: query, metric: false).prefix(20))
    }

    var body: some View {
        let toolHits = foundTools
        let materials = foundMaterials
        let machines = foundMachines
        let threads = foundThreads
        let drills = foundDrills
        let shortcuts = Array(NXShortcutList.search(nx.shortcuts, query: query).prefix(20))
        if toolHits.isEmpty && materials.isEmpty && machines.isEmpty && threads.isEmpty && drills.isEmpty && shortcuts.isEmpty {
            ContentUnavailableView.search(text: query)
        }
        if !toolHits.isEmpty {
            Section {
                ForEach(toolHits) { tool in
                    NavigationLink {
                        ToolDetailView(toolID: tool.id).backLink("Library")
                    } label: {
                        TitleSubtitle(title: tool.name.isEmpty ? "Untitled" : tool.name,
                                      subtitle: LibraryText.subtitle(for: tool.snapshot(), unit: unit, locale: .current))
                    }
                }
            } header: {
                SectionTitle("My Tools")
            }
        }
        if !materials.isEmpty {
            Section {
                ForEach(materials) { material in
                    NavigationLink {
                        CutMaterialEditor(materialID: material.id).backLink("Library")
                    } label: {
                        TitleSubtitle(title: material.values.name, subtitle: material.values.group)
                    }
                }
            } header: {
                SectionTitle("Materials")
            }
        }
        if !machines.isEmpty {
            Section {
                ForEach(machines) { machine in
                    NavigationLink {
                        MachineEditorView(machineID: machine.id).backLink("Library")
                    } label: {
                        TitleSubtitle(title: machine.name, subtitle: MachineText.summary(machine, unit: unit))
                    }
                }
            } header: {
                SectionTitle("Machines")
            }
        }
        if !threads.isEmpty {
            Section {
                ForEach(threads) { row in
                    Button {
                        openChartRow(row)
                    } label: {
                        TapChartRowView(row: row, name: row.designation)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                SectionTitle("Tap Chart")
            }
        }
        if !drills.isEmpty {
            Section {
                ForEach(drills) { drill in
                    ValueRow(title: drill.name,
                             value: "\(ShopFormat.fixed(drill.inches, fractionDigits: 4, locale: .current)) in · \(ShopFormat.fixed(drill.millimeters, fractionDigits: 3, locale: .current)) mm")
                }
            } header: {
                SectionTitle("Drill Chart")
            }
        }
        if !shortcuts.isEmpty {
            Section {
                ForEach(shortcuts) { shortcut in
                    Button {
                        openShortcut(shortcut)
                    } label: {
                        NXShortcutRow(shortcut: shortcut)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                SectionTitle("NX Shortcuts")
            }
        }
    }
}

// MARK: - CNC

/// The CNC tab: Speed & Feed (milling, drilling, tapping), Turning (lathe), and G-Code.
struct CNCHomeView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        MachineFeedScreen().backLink("CNC")
                    } label: {
                        MenuRow(title: "Speed & Feed", symbol: "gauge.with.dots.needle.67percent", color: .green)
                    }
                    .accessibilityIdentifier("cnc-speedFeed")
                    NavigationLink {
                        TurningFeedScreen().backLink("CNC")
                    } label: {
                        MenuRow(title: "Turning", symbol: "arrow.clockwise.circle.fill", color: .teal)
                    }
                    .accessibilityIdentifier("cnc-turning")
                    NavigationLink {
                        GCodeMachinesView().backLink("CNC")
                    } label: {
                        MenuRow(title: "G-Code", symbol: "chevron.left.forwardslash.chevron.right", color: .purple)
                    }
                    .accessibilityIdentifier("cnc-gcode")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("CNC")
        }
    }
}
