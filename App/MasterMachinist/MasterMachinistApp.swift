import SwiftUI
import SwiftData

@main
struct MasterMachinistApp: App {
    private let container: ModelContainer
    @State private var showRecovery: Bool

    init() {
        container = Self.makeContainer()
        // Load the Feeds data now, so a UI-test reset clears it before any screen reads it.
        _ = FeedsStore.shared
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

/// The Library tab's sub menus: My Tool (your own tools), the Tap chart, the Drill chart, Materials, Machines, and Codes.
enum MainSection: String, CaseIterable, Identifiable {
    case library, tapChart, drillChart, materials, machines, codes

    var id: String { rawValue }

    /// The word on the button. The charts show an icon in place of the word "Chart".
    var title: String {
        switch self {
        case .library: return "My Tool"
        case .tapChart: return "Tap"
        case .drillChart: return "Drill"
        case .materials: return "Materials"
        case .machines: return "Machines"
        case .codes: return "Codes"
        }
    }

    var icon: String? {
        switch self {
        case .library: return nil
        case .tapChart: return "tablecells"
        case .drillChart: return "ruler"
        case .materials: return nil
        case .machines: return nil
        case .codes: return nil
        }
    }

    /// What VoiceOver reads.
    var spokenTitle: String {
        switch self {
        case .library: return "My Tool"
        case .tapChart: return "Tap Chart"
        case .drillChart: return "Drill Chart"
        case .materials: return "Materials"
        case .machines: return "Machines"
        case .codes: return "G and M Codes"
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
            FeedsTab()
                .tag(1)
                .tabItem { Label("Feeds", systemImage: "gauge.with.dots.needle.67percent") }
            MathScreen()
                .tag(2)
                .tabItem { Label("Math", systemImage: "function") }
            ComparatorScreen()
                .tag(3)
                .tabItem { Label("Comparator", systemImage: "scope") }
            SettingsView()
                .tag(4)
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

    /// The Library tab: My Tool, the Tap chart, the Drill chart, and Materials, picked from the sub menu just above the tab bar.
    private var mainScreen: some View {
        VStack(spacing: 0) {
            Group {
                switch section {
                case .library:
                    LibraryView()
                case .tapChart:
                    NavigationStack { ChartScreen() }
                case .drillChart:
                    NavigationStack { DrillChartScreen() }
                case .materials:
                    NavigationStack { LibraryMaterialsScreen() }
                case .machines:
                    NavigationStack { LibraryMachinesScreen() }
                case .codes:
                    NavigationStack { CodesScreen() }
                }
            }
            .frame(maxHeight: .infinity)
            Divider()
            HStack(spacing: 6) {
                ForEach(MainSection.allCases) { item in
                    Button {
                        section = item
                    } label: {
                        HStack(spacing: 4) {
                            Text(item.title)
                            if let icon = item.icon {
                                Image(systemName: icon)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(section == item ? Color.white : Theme.blue)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(section == item ? Theme.blue : Theme.blue.opacity(0.12))
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.spokenTitle)
                    .accessibilityAddTraits(section == item ? .isSelected : [])
                    .accessibilityIdentifier("section-\(item.rawValue)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.background)
        }
    }
}
