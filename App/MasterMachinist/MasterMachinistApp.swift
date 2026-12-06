import SwiftUI
import SwiftData

@main
struct MasterMachinistApp: App {
    private let container: ModelContainer
    @State private var showRecovery: Bool

    init() {
        container = Self.makeContainer()
        _showRecovery = State(initialValue: StoreRecovery.didRecover)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.blue)
                .alert("Library could not be opened", isPresented: $showRecovery) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("The app started with an empty library. Your old library file was kept, not deleted. If you have a JSON backup, import it in Settings.")
                }
        }
        .modelContainer(container)
    }

    private static func makeContainer() -> ModelContainer {
        let schema = Schema(versionedSchema: MasterMachinistSchema.Current.self)
        // `-uiTestResetStore` is a UI-test first-launch flag. A normal launch
        // never contains it, so this branch is not taken and the on-disk store
        // is left alone.
        if ProcessInfo.processInfo.arguments.contains("-uiTestResetStore") {
            deletePersistentStore(for: schema)
        }
        do {
            return try ModelContainer(for: schema, migrationPlan: MasterMachinistMigrationPlan.self)
        } catch {
            // The store could not be opened (for example a failed migration).
            // Keep the old files in a dated folder instead of crashing, and start empty.
            // The user is told on launch and can send the folder for recovery.
            moveStoreAside(for: schema)
            StoreRecovery.didRecover = true
            do {
                return try ModelContainer(for: schema, migrationPlan: MasterMachinistMigrationPlan.self)
            } catch {
                fatalError("Could not create ModelContainer: \(error)")
            }
        }
    }

    /// Moves the store files into Application Support/Recovered-<timestamp>.
    private static func moveStoreAside(for schema: Schema) {
        let storeURL = ModelConfiguration(schema: schema).url
        let folder = storeURL.deletingLastPathComponent()
        let prefix = storeURL.lastPathComponent
        let fm = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        let target = folder.appendingPathComponent("Recovered-\(stamp)", isDirectory: true)
        guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            return
        }
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        for item in items where item.lastPathComponent.hasPrefix(prefix) {
            try? fm.moveItem(at: item, to: target.appendingPathComponent(item.lastPathComponent))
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

enum StoreRecovery {
    /// Set when the saved library could not be opened and was moved aside.
    static var didRecover = false
}

/// The three parts of the app's main screen, picked from one menu at the top.
enum MainSection: String, CaseIterable, Identifiable {
    case library, tapChart, drillChart

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library: return "Library"
        case .tapChart: return "Tap Chart"
        case .drillChart: return "Drill Chart"
        }
    }
}

struct RootView: View {
    @State private var tab = 0
    @State private var section: MainSection = Self.opensOnChart ? .tapChart : .library
    @ObservedObject private var saves = SaveReporter.shared

    /// CI passes `-TapDrillChart` so the chart screenshot is not the home screen.
    /// A normal launch stays on the library.
    private static var opensOnChart: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-TapDrillChart") || args.contains("--show-chart")
    }

    var body: some View {
        TabView(selection: $tab) {
            mainScreen
                .tag(0)
                .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            SettingsView()
                .tag(2)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .alert("Not saved", isPresented: Binding(
            get: { saves.message != nil },
            set: { if !$0 { saves.message = nil } }
        )) {
            Button("OK", role: .cancel) { saves.message = nil }
        } message: {
            Text(saves.message ?? "")
        }
    }

    /// Library, Tap Chart, and Drill Chart share one screen. The menu at the top switches between them.
    private var mainScreen: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $section) {
                ForEach(MainSection.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("main-section")
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Theme.background)
            Group {
                switch section {
                case .library:
                    LibraryView()
                case .tapChart:
                    NavigationStack { ChartScreen() }
                case .drillChart:
                    NavigationStack { DrillChartScreen() }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}
