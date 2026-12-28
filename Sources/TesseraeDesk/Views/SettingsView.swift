import SwiftUI
import AppKit
import TesseraeCore

public struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var testResult: (ok: Bool, text: String)?
    @State private var isTesting = false
    @State private var copiedDiagnostics = false

    public init() {}

    public var body: some View {
        TabView {
            connectionTab
                .tabItem {
                    Label("Connection", systemImage: "network")
                }

            integrationsTab
                .tabItem {
                    Label("Integrations", systemImage: "key.horizontal")
                }

            syncTab
                .tabItem {
                    Label("Sync & Cache", systemImage: "arrow.triangle.2.circlepath")
                }

            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "paintbrush")
                }
        }
        .padding(.top, 6)
    }

    // MARK: - 1. Connection

    private var connectionTab: some View {
        @Bindable var state = appState

        return VStack(spacing: 14) {
            // Live status summary banner
            HStack(spacing: 12) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(appState.isDemoMode ? "Demo Preview Mode" : (appState.settings.serverURL.isEmpty ? "No server configured" : appState.settings.serverURL))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if appState.isAuthenticated && !appState.isDemoMode {
                    Text("Connected")
                        .inkBadge(color: StudioPalette.inkLive)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(StudioPalette.elevatedSurface))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.8))

            Form {
                Section("Server Endpoint") {
                    TextField("Server URL", text: $state.settings.serverURL, prompt: Text(ConnectionSettings.placeholderURL))
                        .font(.system(size: 12.5, design: .monospaced))
                    HStack(spacing: 10) {
                        Button {
                            Task {
                                isTesting = true
                                testResult = nil
                                await appState.probeServer()
                                isTesting = false
                                testResult = appState.serverReachable
                                    ? (true, "Reachable (/healthz ok)")
                                    : (false, "Could not reach server")
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if isTesting { ProgressView().controlSize(.mini) }
                                Text("Test Connection")
                            }
                        }
                        .disabled(isTesting || appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if !appState.settings.recentServerURLs.isEmpty {
                            Menu("Recent") {
                                ForEach(appState.settings.recentServerURLs, id: \.self) { url in
                                    Button(url) {
                                        appState.settings.serverURL = url
                                    }
                                }
                            }
                            .menuStyle(.borderedButton)
                            .fixedSize()
                        }

                        if let res = testResult {
                            Label(res.text, systemImage: res.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(res.ok ? StudioPalette.inkLive : StudioPalette.inkError)
                        }
                        Spacer()
                    }
                    if appState.settings.isPlainHTTP {
                        Label(
                            appState.settings.isLocalHost
                                ? "Plain HTTP — credentials are unencrypted on your local network."
                                : "Plain HTTP to a non-local host — HTTPS is strongly recommended.",
                            systemImage: appState.settings.isLocalHost ? "lock.open" : "exclamationmark.triangle.fill"
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(appState.settings.isLocalHost ? Color.secondary : StudioPalette.inkInterval)
                    }
                }

                Section {
                    TextField("Username", text: $state.settings.username)
                        .font(.system(size: 12.5, design: .monospaced))
                    SecureField("Password", text: $state.passwordInput, prompt: Text("Tesserae admin password"))
                } header: {
                    HStack(spacing: 6) {
                        Text("Account")
                        Spacer()
                        Label("Stored in macOS Keychain", systemImage: "lock.fill")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            Spacer(minLength: 0)

            Divider()

            HStack {
                if appState.isAuthenticated {
                    Button("Sign Out", role: .destructive) {
                        Task { await appState.signOut() }
                    }
                }
                Spacer()
                Button {
                    Task { await appState.signInAndLoad() }
                } label: {
                    HStack(spacing: 6) {
                        if appState.isBusy { ProgressView().controlSize(.small) }
                        Text("Save & Reconnect")
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.isBusy || appState.passwordInput.isEmpty)
            }
        }
        .padding(18)
    }

    // MARK: - 2. Integrations

    private var integrationsTab: some View {
        @Bindable var state = appState

        return VStack(alignment: .leading, spacing: 14) {
            Form {
                Section {
                    SecureField("MCP Bearer Token", text: $state.mcpTokenInput, prompt: Text("Optional token from Tesserae's Agent page"))
                        .font(.system(size: 12, design: .monospaced))

                    Text("Optionally unlocks fallback page edits, detailed firmware info, overlay v2 zones, and deck cache metrics.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    HStack {
                        if !appState.mcpTokenInput.isEmpty {
                            Button("Clear Token", role: .destructive) {
                                appState.mcpTokenInput = ""
                                KeychainStore.delete(serverURL: appState.settings.serverURL, kind: .mcpToken)
                            }
                            .controlSize(.small)
                        }
                        Spacer()
                        Button("Save Token & Sync") {
                            Task { await appState.signInAndLoad() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                } header: {
                    HStack {
                        Text("Tesserae MCP API (Optional)")
                        Spacer()
                        Label("Keychain", systemImage: "lock.fill")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Home Assistant Entities") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(appState.haEntities.isEmpty ? "No entities loaded" : "\(appState.haEntities.count) entities available")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("Pulled automatically from Tesserae's /api/conditions/ha-entities endpoint for condition autocomplete.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            Task { await appState.refreshHAEntities() }
                        } label: {
                            HStack(spacing: 5) {
                                if appState.isRefreshingEntities { ProgressView().controlSize(.mini) }
                                Text("Refresh")
                            }
                        }
                        .disabled(!appState.isAuthenticated || appState.isRefreshingEntities)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
        .padding(18)
    }

    // MARK: - 3. Sync & Cache

    private var syncTab: some View {
        @Bindable var state = appState

        return VStack(alignment: .leading, spacing: 14) {
            Form {
                Section("Live Refresh") {
                    Picker("Auto-Refresh Interval", selection: $state.settings.refreshCadence) {
                        ForEach(RefreshCadence.allCases) { c in
                            Text(c.displayName).tag(c)
                        }
                    }
                    .onChange(of: state.settings.refreshCadence) { _, _ in
                        appState.restartBackgroundLoops()
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Live Event Stream (SSE)")
                                .font(.system(size: 12.5, weight: .medium))
                            Text("Streams push, render, and condition logs in real time.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(appState.sseConnected ? "Connected" : "Idle")
                            .inkBadge(color: appState.sseConnected ? StudioPalette.inkLive : StudioPalette.inkPaused)
                        Toggle("", isOn: $state.settings.liveEventsEnabled)
                            .labelsHidden()
                            .onChange(of: state.settings.liveEventsEnabled) { _, _ in
                                appState.restartBackgroundLoops()
                            }
                    }
                }

                Section("Local Cache & Presets") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Startup Snapshot Cache")
                                .font(.system(size: 12.5, weight: .medium))
                            Text(appState.hasCachedSnapshot ? "Active — opens instantly with last-known data." : "Will be created after the next sync.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Clear Cache") {
                            appState.clearLocalCache()
                        }
                        .controlSize(.small)
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Saved Presets")
                                .font(.system(size: 12.5, weight: .medium))
                            Text("\(appState.presets.count) local snapshot(s) in Application Support.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Show in Finder") {
                            let dir = PresetStore.defaultFileURL.deletingLastPathComponent()
                            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(dir)
                        }
                        .controlSize(.small)
                    }
                }

                Section {
                    LabeledContent("Server Version") {
                        Text(appState.serverVersion.map { "v\($0)" } ?? "Unknown")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("Auth Mode") {
                        Text(appState.authModeLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("MCP Token") {
                        Text(appState.hasMCPTokenConfigured ? "Configured" : "Not set")
                            .font(.system(size: 11.5))
                            .foregroundStyle(appState.hasMCPTokenConfigured ? StudioPalette.inkLive : .secondary)
                    }
                    LabeledContent("Snapshot Cache") {
                        Text(appState.hasCachedSnapshot ? "Active" : "Empty")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    if let err = appState.lastError, !err.isEmpty {
                        LabeledContent("Last Error") {
                            Text(err)
                                .font(.system(size: 11))
                                .foregroundStyle(StudioPalette.inkError)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .help(err)
                        }
                    }
                } header: {
                    HStack {
                        Text("Diagnostics")
                        Spacer()
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(appState.diagnosticsSummary(), forType: .string)
                            copiedDiagnostics = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.6))
                                copiedDiagnostics = false
                            }
                        } label: {
                            Label(copiedDiagnostics ? "Copied" : "Copy Diagnostics", systemImage: copiedDiagnostics ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .buttonStyle(.borderless)
                    }
                } footer: {
                    Text("Diagnostics exclude passwords and MCP tokens, but include your server URL and last error — review before sharing publicly.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
        .padding(18)
    }

    // MARK: - 4. Appearance & About

    private var appearanceTab: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let bundleId = Bundle.main.bundleIdentifier ?? "com.franky.tesseraedesk"

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Theme")
                    .font(.system(size: 13, weight: .semibold))

                HStack(spacing: 12) {
                    themeCard(.system, title: "Follow System", topColor: Color(red: 0.96, green: 0.96, blue: 0.97), bottomColor: Color(red: 0.14, green: 0.14, blue: 0.15))
                    themeCard(.light, title: "Light", topColor: Color.white, bottomColor: Color(red: 0.93, green: 0.93, blue: 0.95))
                    themeCard(.dark, title: "Dark", topColor: Color(red: 0.17, green: 0.17, blue: 0.19), bottomColor: Color(red: 0.11, green: 0.11, blue: 0.12))
                }
            }

            Divider()

            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Tesserae Desk")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Version \(version) · \(bundleId)")
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("All lineup and rule edits stay staged locally until you press Deploy.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StudioPalette.elevatedSurface))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.8))

            Spacer()
        }
        .padding(22)
    }

    private func themeCard(_ choice: AppearanceChoice, title: String, topColor: Color, bottomColor: Color) -> some View {
        let selected = appState.settings.appearance == choice
        return Button {
            appState.settings.appearance = choice
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [topColor, bottomColor], startPoint: .topLeading, endPoint: .bottomTrailing))
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(StudioPalette.inkCycle).frame(width: 44, height: 6)
                        RoundedRectangle(cornerRadius: 2).fill(StudioPalette.inkLive.opacity(0.85)).frame(width: 34, height: 6)
                    }
                }
                .frame(height: 58)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : StudioPalette.hairline, lineWidth: selected ? 2 : 0.75)
                )

                HStack(spacing: 5) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 11))
                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                    Text(title)
                        .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var statusColor: Color {
        if appState.isDemoMode { return StudioPalette.inkPending }
        if appState.isAuthenticated && appState.serverReachable { return StudioPalette.inkLive }
        if appState.hasCachedSnapshot { return StudioPalette.inkInterval }
        return StudioPalette.inkError
    }

    private var statusSubtitle: String {
        if let last = appState.lastSyncedAt {
            let f = DateFormatter()
            f.dateFormat = "HH:mm:ss"
            return "\(appState.connectionStatusText) · Last synced \(f.string(from: last))"
        }
        return appState.connectionStatusText
    }
}
