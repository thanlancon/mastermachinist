import SwiftUI
import SwiftData

@main
struct MasterMachinistApp: App {
    private let container: ModelContainer

    init() {
        container = Self.makeContainer()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.blue)
        }
        .modelContainer(container)
    }

    private static let storedTypes: [any PersistentModel.Type] = [
        SDTool.self, SDMaterial.self, SDCustomMaterial.self, SDChartEdit.self, SDPreference.self
    ]

    private static func makeContainer() -> ModelContainer {
        let schema = Schema(storedTypes)
        // `-uiTestResetStore` is a UI-test first-launch flag. A normal launch
        // never contains it, so this branch is not taken and the on-disk store
        // is left alone.
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetStore") {
            deletePersistentStore(for: schema)
        }
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    /// Removes the default on-disk SwiftData store so the next container is empty.
    /// Used only when `-uiTestResetStore` is in the launch arguments.
    private static func deletePersistentStore(for schema: Schema) {
        let storeURL = ModelConfiguration(schema: schema).url
        let folder = storeURL.deletingLastPathComponent()
        let prefix = storeURL.lastPathComponent
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for item in items where item.lastPathComponent.hasPrefix(prefix) {
            try? fm.removeItem(at: item)
        }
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
