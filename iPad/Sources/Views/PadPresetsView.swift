import SwiftUI
import UniformTypeIdentifiers

private struct PresetJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

public struct PadPresetsView: View {
    @Environment(PadAppState.self) private var appState
    @State private var presetName = ""
    @State private var presetNotes = ""
    @State private var showImporter = false
    @State private var exportDocument: PresetJSONDocument?
    @State private var exportFileName = "tesserae-presets"
    @State private var showExporter = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("Snapshot Current Fleet Lineup").font(.system(size: 16, weight: .bold, design: .rounded))
                            Spacer()
                            importExportButtons
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Snapshot Current Fleet Lineup").font(.system(size: 16, weight: .bold, design: .rounded))
                            importExportButtons
                        }
                    }

                    Text("Save named profiles, share them via JSON, and stage them back anytime before pressing Deploy.")
                        .font(.system(size: 12.5)).foregroundStyle(.secondary)

                    TextField("Profile name", text: $presetName).textFieldStyle(.roundedBorder)
                    TextField("Optional note", text: $presetNotes).textFieldStyle(.roundedBorder)
                    Button {
                        let clean = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        appState.saveCurrentAsPreset(name: clean, notes: presetNotes.trimmingCharacters(in: .whitespaces))
                        presetName = ""; presetNotes = ""
                    } label: {
                        Label("Save Snapshot", systemImage: "square.and.arrow.down")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(StudioPalette.inkCycle)
                    .disabled(presetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(18)
                .studioCard(cornerRadius: 16)

                if appState.presets.isEmpty {
                    ContentUnavailableView("No Saved Presets", systemImage: "tray.full", description: Text("Snapshots stay stored locally on your iPad."))
                        .frame(height: 180)
                        .studioCard(cornerRadius: 14)
                } else {
                    ForEach(appState.presets) { preset in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                Image(systemName: "square.stack.3d.up.fill").font(.system(size: 22)).foregroundStyle(StudioPalette.inkCycle)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name).font(.system(size: 15, weight: .bold, design: .rounded))
                                    Text("\(preset.lineups.count) lineups · \(preset.lineups.filter(\.enabled).count) enabled · \(preset.createdAt.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.system(size: 12)).foregroundStyle(.secondary)
                                    if !preset.notes.isEmpty {
                                        Text(preset.notes).font(.system(size: 12)).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                            }
                            HStack(spacing: 10) {
                                Button("Stage & Review") {
                                    appState.stagePreset(preset)
                                    if appState.staging.hasPendingChanges { appState.showDeploySheet = true }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(StudioPalette.inkPending)
                                Button {
                                    prepareExport([preset], name: TimelineMath.slugify(preset.name))
                                } label: { Label("Export", systemImage: "square.and.arrow.up") }
                                .buttonStyle(.bordered)
                                Spacer()
                                Button(role: .destructive) { appState.deletePreset(id: preset.id) } label: {
                                    Image(systemName: "trash").frame(width: 34, height: 34)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(16)
                        .studioCard(cornerRadius: 15)
                    }
                }
            }
            .padding(18)
        }
        .scrollDismissesKeyboard(.interactively)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { appState.importPresets(from: url) }
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json, defaultFilename: exportFileName) { result in
            if case .success = result { appState.showToast("Exported preset JSON") }
        }
    }

    private var importExportButtons: some View {
        HStack(spacing: 8) {
            Button { showImporter = true } label: { Label("Import", systemImage: "square.and.arrow.down.on.square") }
                .buttonStyle(.bordered).controlSize(.small)
            Button { prepareExport(appState.presets, name: "tesserae-presets") } label: { Label("Export All", systemImage: "square.and.arrow.up") }
                .buttonStyle(.bordered).controlSize(.small)
                .disabled(appState.presets.isEmpty)
        }
    }

    private func prepareExport(_ list: [LineupPreset], name: String) {
        guard let data = try? PresetStore.exportData(list) else { return }
        exportFileName = name
        exportDocument = PresetJSONDocument(data: data)
        showExporter = true
    }
}
