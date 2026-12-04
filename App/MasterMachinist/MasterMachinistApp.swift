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
    @State private var tab = ProcessInfo.processInfo.arguments.contains("--show-chart") ? 1 : 0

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
