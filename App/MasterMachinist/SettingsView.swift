import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import MachinistCore

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var tools: [SDTool]
    @Query private var customs: [SDCustomMaterial]
    @Query private var preferences: [SDPreference]

    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue
    @ObservedObject private var store = FeedsStore.shared
    @ObservedObject private var codes = CodeLibrary.shared
    @State private var importer = false
    @State private var pendingImport: LibrarySnapshot?
    @State private var share: SharePayload?
    @State private var alertMessage: String?

    private var preference: SDPreference? { preferences.first }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("in | mm for the whole app", selection: Binding(
                        get: { UnitSystem(rawValue: unitRaw) ?? .inch },
                        set: { unitRaw = $0.rawValue }
                    )) {
                        Text("Inch").tag(UnitSystem.inch)
                        Text("Metric").tag(UnitSystem.metric)
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("settings-unit")
                } header: {
                    SectionTitle("Units")
                } footer: {
                    Text("Every screen follows this, and the in | mm switch on any screen changes it too. Saved numbers stay the same.")
                }
                Section {
                    NavigationLink {
                        ManufacturersView().backLink("Settings")
                    } label: {
                        ValueRow(title: "Manufacturers", value: "\(store.manufacturers.count)")
                    }
                    .accessibilityIdentifier("settings-manufacturers")
                } header: {
                    SectionTitle("Shop lists")
                }
                Section {
                    ForEach(codes.machines) { machine in
                        NavigationLink {
                            CodeFilesView(machine: machine).backLink("Settings")
                        } label: {
                            ValueRow(title: machine.name, value: machine.kinds.count == 1 ? "1 file" : "\(machine.kinds.count) files")
                        }
                        .accessibilityIdentifier("code-files-\(machine.id)")
                    }
                } header: {
                    SectionTitle("G-Code files")
                } footer: {
                    Text("Import, share, or restore each machine's code files.")
                }
                Section {
                    actionRow("Export JSON") { exportJSON() }
                    actionRow("Export CSV") { exportCSV() }
                    actionRow("Import") { importer = true }
                } header: {
                    SectionTitle("Backup")
                } footer: {
                    Text("JSON is a full backup: tools, materials, notes, favorites, machines, and manufacturers. CSV is the same library as a spreadsheet. Nothing is uploaded.")
                }
                Section {
                    ValueRow(title: "Version", value: versionText)
                } header: {
                    SectionTitle("About")
                } footer: {
                    Text("MasterMachinist by Happyhaa LLC. The library stays on this iPhone, with no account and no network. A lost phone loses the library unless you exported a backup.")
                }
            }
            .navigationTitle("Settings")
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

    private func actionRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .foregroundStyle(Theme.label)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
