import SwiftUI
import SwiftData

@main
struct MasterMachinistApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.blue)
        }
        .modelContainer(for: [SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDChartEdit.self, SDPreference.self])
    }
}

struct RootView: View {
    @State private var tab = Self.opensOnChart ? 1 : 0

    /// CI passes `-TapDrillChart` so the chart screenshot is not the home tab.
    /// A normal launch stays on the library.
    private static var opensOnChart: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-TapDrillChart") || args.contains("--show-chart")
    }

    var body: some View {
        TabView(selection: $tab) {
            LibraryView()
                .tag(0)
                .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            NavigationStack {
                ChartScreen()
            }
            .tag(1)
            .tabItem { Label("Chart", systemImage: "tablecells.fill") }
            SettingsView()
                .tag(2)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
