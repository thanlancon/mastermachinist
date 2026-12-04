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
    var body: some View {
        TabView {
            LibraryView()
                .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            NavigationStack {
                ChartScreen()
            }
            .tabItem { Label("Chart", systemImage: "tablecells.fill") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
