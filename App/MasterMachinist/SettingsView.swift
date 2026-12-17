import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MachinistCore

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var tools: [SDTool]
    @Query private var customs: [SDCustomMaterial]
    @Query private var preferences: [SDPreference]

    @State private var pendingUnit: UnitSystem?
    @State private var confirmUnit = false
    @State private var importer = false
    @State private var pendingImport: LibrarySnapshot?
    @State private var share: SharePayload?
    @State private var alertMessage: String?

    private var preference: SDPreference? { preferences.first }

    var body: some View {
        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Open the app in", selection: Binding(
                        get: { preference?.defaultUnit ?? .inch },
                        set: { newValue in
                            guard newValue != preference?.defaultUnit else { return }
                            pendingUnit = newValue
                            confirmUnit = true
                        }
                    )) {
                        Text("Inch").tag(UnitSystem.inch)
                        Text("Metric").tag(UnitSystem.metric)
                    }
                    Text("Inch is the default. Changing it does not rewrite stored numbers. A tool can still override it.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                Section {
                    NavigationLink("Manufacturers") { ManufacturersView() }
                        .accessibilityIdentifier("settings-manufacturers")
                } footer: {
                    Text("The names the tool's Manufacturer picker shows.")
                }
                Section {
                    NavigationLink("G-Code files") { CodeFilesMachinesView() }
                        .accessibilityIdentifier("settings-code-files")
                } footer: {
                    Text("Import, share, or restore each machine's G code, M code, Macro, Variables, and Probe files.")
                }
                Section("Backup") {
                    Button("Export JSON") { exportJSON() }
                    Button("Export CSV") { exportCSV() }
                    Button("Import") { importer = true }
                    Text("JSON is a full backup: tools, materials, notes, favorites, machines, and manufacturers. Backups from older versions still import. CSV is the same library as a spreadsheet. Nothing is uploaded.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                Section("About") {
                    LabeledContent("App", value: "MasterMachinist")
                    LabeledContent("Version", value: versionText)
                    LabeledContent("From", value: "Happyhaa LLC")
                    Text("The library stays on this iPhone. There is no account and no network. A lost phone loses the library unless you exported a backup.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog("Change the default unit?", isPresented: $confirmUnit, titleVisibility: .visible) {
                Button("Use \(pendingUnit == .metric ? "metric" : "inch")") {
                    if let pendingUnit, let preference {
                        preference.defaultUnit = pendingUnit
                        context.saveOrReport()
                    }
                }
                Button("Cancel", role: .cancel) { pendingUnit = nil }
            } message: {
                Text("Screens open in the unit you pick. Numbers already saved stay the same.")
            }
            .fileImporter(isPresented: $importer, allowedContentTypes: [.json, .commaSeparatedText, .plainText, .text]) { result in
                loadImport(result)
            }
            .confirmationDialog("How should this file be applied?", isPresented: Binding(
                get: { pendingImport != nil },
                set: { if !$0 { pendingImport = nil } }
            ), titleVisibility: .visible) {
                Button("Merge") { applyImport(.merge) }
                Button("Replace library", role: .destructive) { applyImport(.replace) }
                Button("Cancel", role: .cancel) { pendingImport = nil }
            } message: {
                Text("Merge adds tools and keeps what is already here. Replace removes this iPhone’s library and uses the file.")
            }
            .sheet(item: $share) { payload in
                ActivityView(items: [payload.url]) { share = nil }
            }
            .alert("Backup", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .task {
                _ = LibraryController.preference(in: context)
            }
        }
    }

    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    private func currentSnapshot() -> LibrarySnapshot {
        let preference = LibraryController.preference(in: context)
        return LibraryController.snapshot(tools: tools, customMaterials: customs, preference: preference)
    }

    private func exportJSON() {
        do {
            let data = try BackupCodec.encodeJSON(currentSnapshot())
            writeAndShare(data, name: "MasterMachinist-backup.json")
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func exportCSV() {
        let text = BackupCodec.encodeCSV(currentSnapshot())
        writeAndShare(Data(text.utf8), name: "MasterMachinist-library.csv")
    }

    private func writeAndShare(_ data: Data, name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            share = SharePayload(url: url)
        } catch {
            alertMessage = "Could not write the backup file."
        }
    }

    private func loadImport(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            pendingImport = try BackupCodec.decode(data: data)
        } catch let error as BackupError {
            alertMessage = error.description
        } catch {
            alertMessage = "Could not read that file."
        }
    }

    private func applyImport(_ mode: ImportMode) {
        guard let snapshot = pendingImport else { return }
        do {
            try LibraryController.apply(snapshot, mode: mode, in: context)
            pendingImport = nil
            alertMessage = mode == .merge ? "Merged into the library on this iPhone." : "Replaced the library on this iPhone."
        } catch {
            alertMessage = "Could not apply the backup."
        }
    }
}
