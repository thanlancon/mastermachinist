import SwiftUI
import SwiftData
import MachinistCore

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(AppUnit.key) private var unitRaw = UnitSystem.inch.rawValue
    @ObservedObject private var store = FeedsStore.shared
    @ObservedObject private var transfers = TransferStore.shared
    @State private var importing = false
    @State private var exporting = false
    @State private var confirmUndo = false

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
                    actionRow("Export to a file", "Choose what to save", "settings-export") { exporting = true }
                    actionRow("Import from a file", "Choose what to bring in", "settings-import") { importing = true }
                    if let undo = transfers.undo {
                        Button {
                            confirmUndo = true
                        } label: {
                            TitleSubtitle(title: "Undo last import", subtitle: "\(undo.date.formatted(date: .abbreviated, time: .shortened)) · \(undo.changes) \(undo.changes == 1 ? "change" : "changes")")
                        }
                        .accessibilityIdentifier("settings-undo")
                    }
                    NavigationLink {
                        RestoreDataView().backLink("Settings")
                    } label: {
                        TitleSubtitle(title: "Restore built-in data", subtitle: "CNC codes, NX shortcuts, materials")
                    }
                    .accessibilityIdentifier("settings-restore")
                } header: {
                    SectionTitle("Import & Export")
                } footer: {
                    Text("Files go only where you save or send them.")
                }
                Section {
                    ValueRow(title: "Version", value: versionText)
                } header: {
                    SectionTitle("About")
                } footer: {
                    Text("MasterMachinist by Happyhaa LLC. The library stays on this iPhone, with no account and no network. A lost phone loses the library unless you exported it to a file.")
                }
            }
            .navigationTitle("Settings")
            .dataTransfer(nil, importing: $importing, exporting: $exporting)
            .undoImport(isPresented: $confirmUndo)
            .task {
                _ = LibraryController.preference(in: context)
            }
        }
    }

    private func actionRow(_ title: String, _ subtitle: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                TitleSubtitle(title: title, subtitle: subtitle)
                    .foregroundStyle(Theme.label)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
