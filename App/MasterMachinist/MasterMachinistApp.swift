import SwiftUI
import SwiftData
import MachinistCore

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

struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var tab = 0
    @ObservedObject private var saves = SaveReporter.shared
    /// The one in | mm choice for the whole app.
    @AppStorage(AppUnit.key) private var unitRaw = ""

    /// CI passes `-TapDrillChart` so the chart screenshot is not the home screen.
    /// A normal launch stays on the Library list.
    private static var opensOnChart: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-TapDrillChart") || args.contains("--show-chart")
    }

    var body: some View {
        TabView(selection: $tab) {
            LibraryHomeView(opensOnChart: Self.opensOnChart)
                .tag(0)
                .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            CNCHomeView()
                .tag(1)
                .tabItem { Label("CNC", systemImage: "gearshape.2.fill") }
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
        .task {
            // The first launch after the update starts from the Settings default the user picked before.
            let preference = LibraryController.preference(in: context)
            if UnitSystem(rawValue: unitRaw) == nil {
                unitRaw = preference.defaultUnit.rawValue
            }
            let appUnit = UnitSystem(rawValue: unitRaw) ?? .inch
            HiddenDigitsCleanup.runOnce(context: context, book: FeedsStore.shared.book, unit: appUnit)
            HiddenDigitsCleanup.moveThreadMillsOnce(context: context, book: FeedsStore.shared.book, unit: appUnit)
        }
        .onChange(of: unitRaw) { _, newValue in
            // Backups and new tools still read the Settings default, so keep it the same as the app-wide choice.
            guard let unit = UnitSystem(rawValue: newValue) else { return }
            let preference = LibraryController.preference(in: context)
            if preference.defaultUnit != unit {
                preference.defaultUnit = unit
                context.saveOrReport()
            }
        }
    }
}

/// Before 1.33, speeds filled from the Materials list were saved unrounded (an IPR of 0.003536 showed as 0.0035,
/// and the IPM used the hidden digits). Once, round the saved values that are still those untouched defaults.
enum HiddenDigitsCleanup {
    static let key = "hiddenDigitsCleanup.v1"

    @MainActor
    static func runOnce(context: ModelContext, book: CutMaterialBook, unit: UnitSystem) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        guard let rows = try? context.fetch(FetchDescriptor<SDMaterial>()) else { return }
        var changed = false
        for row in rows {
            guard let tool = row.tool,
                  let source = ToolSpeedDefaultsMath.source(id: row.sourceMaterialID, name: row.name, in: book),
                  let exact = ToolSpeedDefaultsMath.exactDefaults(kind: tool.kind, diameterInches: tool.cuttingDiameterInches,
                                                                  flutes: tool.fluteCount, pitchInches: tool.pitchInches,
                                                                  toolMaterial: tool.toolMaterial, material: source.values)
            else { continue }
            var snapshot = row.snapshot()
            if ToolSpeedDefaultsMath.roundUntouchedDefaults(&snapshot, exact: exact, unit: unit) {
                row.apply(snapshot)
                changed = true
            }
        }
        if changed { context.saveOrReport() }
    }

    static let threadMillKey = "threadMillFeedPerTooth.v1"

    /// Once: thread mills now feed by FPT (RPM × flutes × FPT), so saved thread mill materials get a chip load.
    @MainActor
    static func moveThreadMillsOnce(context: ModelContext, book: CutMaterialBook, unit: UnitSystem) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: threadMillKey) else { return }
        defaults.set(true, forKey: threadMillKey)
        guard let rows = try? context.fetch(FetchDescriptor<SDMaterial>()) else { return }
        var changed = false
        for row in rows {
            guard let tool = row.tool, tool.toolType == .threadMill,
                  let source = ToolSpeedDefaultsMath.source(id: row.sourceMaterialID, name: row.name, in: book),
                  let start = ToolSpeedDefaultsMath.defaults(kind: .endMill, diameterInches: tool.cuttingDiameterInches,
                                                             flutes: tool.fluteCount, pitchInches: tool.pitchInches,
                                                             toolMaterial: tool.toolMaterial, material: source.values,
                                                             unit: unit, threadMill: true)
            else { continue }
            let oldTap = ToolSpeedDefaultsMath.exactDefaults(kind: .tap, diameterInches: tool.cuttingDiameterInches,
                                                             flutes: tool.fluteCount, pitchInches: tool.pitchInches,
                                                             toolMaterial: tool.toolMaterial, material: source.values)
            var snapshot = row.snapshot()
            if ToolSpeedDefaultsMath.moveThreadMillToFeedPerTooth(&snapshot, oldTap: oldTap, threadMill: start) {
                row.apply(snapshot)
                changed = true
            }
        }
        if changed { context.saveOrReport() }
    }
}
