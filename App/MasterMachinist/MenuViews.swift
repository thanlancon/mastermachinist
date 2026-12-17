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
    case tools, materials, machines, tapChart, drillChart
}

/// The Library tab: My shop (My Tools, Materials, Machines) and Charts (Tap, Drill).
struct LibraryHomeView: View {
    @Query private var tools: [SDTool]
    @ObservedObject private var store = FeedsStore.shared
    @State private var path: [LibraryRoute]

    init(opensOnChart: Bool = false) {
        _path = State(initialValue: opensOnChart ? [.tapChart] : [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("My shop") {
                    link(.tools, "My Tools", "wrench.and.screwdriver.fill", Theme.blue, count: tools.count)
                    link(.materials, "Materials", "cube.fill", .green, count: store.book.materials.count)
                    link(.machines, "Machines", "gearshape.fill", .orange, count: store.bench.machines.count)
                }
                Section("Charts") {
                    link(.tapChart, "Tap Chart", "tablecells", .indigo)
                    link(.drillChart, "Drill Chart", "ruler", .pink)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Library")
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .tools: LibraryView()
                case .materials: LibraryMaterialsScreen()
                case .machines: LibraryMachinesScreen()
                case .tapChart: ChartScreen()
                case .drillChart: DrillChartScreen()
                }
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

// MARK: - CNC

/// The CNC tab: Speed & Feed and G-Code.
struct CNCHomeView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        MachineFeedScreen()
                    } label: {
                        MenuRow(title: "Speed & Feed", symbol: "gauge.with.dots.needle.67percent", color: .green)
                    }
                    .accessibilityIdentifier("cnc-speedFeed")
                    NavigationLink {
                        GCodeMachinesView()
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
