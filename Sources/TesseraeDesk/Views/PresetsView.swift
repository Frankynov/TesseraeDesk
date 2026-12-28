import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TesseraeCore

public struct PresetsView: View {
    @Environment(AppState.self) private var appState
    @State private var presetName = ""
    @State private var presetNotes = ""

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Save current snapshot card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Snapshot Current Fleet Lineup")
                            .font(.system(size: 14.5, weight: .semibold))
                        Spacer()
                        Button {
                            importPresetsPanel()
                        } label: {
                            Label("Import JSON…", systemImage: "square.and.arrow.down.on.square")
                        }
                        .controlSize(.small)

                        Button {
                            exportPresetsPanel(appState.presets, defaultFileName: "tesserae-presets.json")
                        } label: {
                            Label("Export All…", systemImage: "square.and.arrow.up")
                        }
                        .controlSize(.small)
                        .disabled(appState.presets.isEmpty)
                    }
                    Text("Save a named profile (like \"Normal Week\", \"Guests\", or \"Vacation\"), export or share it as JSON, and stage it back anytime before pressing Deploy.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        TextField("Profile name", text: $presetName)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 260)
                        TextField("Optional note", text: $presetNotes)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            let clean = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            appState.saveCurrentAsPreset(name: clean, notes: presetNotes.trimmingCharacters(in: .whitespaces))
                            presetName = ""
                            presetNotes = ""
                        } label: {
                            Label("Save Snapshot", systemImage: "square.and.arrow.down")
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(presetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(16)
                .studioCard(cornerRadius: 10)

                if appState.presets.isEmpty {
                    ContentUnavailableView(
                        "No Saved Presets",
                        systemImage: "tray.full",
                        description: Text("Snapshots are stored locally on your Mac in Application Support/TesseraeDesk.")
                    )
                    .frame(height: 200)
                } else {
                    ForEach(appState.presets) { preset in
                        HStack(spacing: 14) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 18))
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(preset.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                HStack(spacing: 8) {
                                    Text("\(preset.lineups.count) lineups")
                                    Text("·")
                                    Text("\(preset.lineups.filter(\.enabled).count) enabled")
                                    Text("·")
                                    Text(preset.createdAt, style: .date)
                                }
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                if !preset.notes.isEmpty {
                                    Text(preset.notes)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button("Stage & Review") {
                                appState.stagePreset(preset)
                                if appState.staging.hasPendingChanges {
                                    appState.showDeploySheet = true
                                }
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                exportPresetsPanel([preset], defaultFileName: "\(TimelineMath.slugify(preset.name)).json")
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .buttonStyle(.borderless)
                            .help("Export this preset as JSON")

                            Button(role: .destructive) {
                                appState.deletePreset(id: preset.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Delete preset")
                        }
                        .padding(16)
                        .studioCard(cornerRadius: 14)
                    }
                }
            }
            .padding(22)
        }
    }

    private func importPresetsPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a Tesserae Desk preset JSON file to import."
        if panel.runModal() == .OK, let url = panel.url {
            appState.importPresets(from: url)
        }
    }

    private func exportPresetsPanel(_ list: [LineupPreset], defaultFileName: String) {
        guard !list.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = defaultFileName
        panel.message = "Export preset snapshot(s) as JSON."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try appState.exportPresetsJSON(list)
            try data.write(to: url, options: .atomic)
            appState.showToast("Exported \(list.count) preset(s) to \(url.lastPathComponent)")
        } catch {
            appState.showToast("Export failed: \(error.localizedDescription)", isError: true)
        }
    }
}
