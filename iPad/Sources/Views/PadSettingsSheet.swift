import SwiftUI
import UIKit

public struct PadSettingsSheet: View {
    @Environment(PadAppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var testResult: (ok: Bool, text: String)?
    @State private var isTesting = false
    @State private var copiedDiagnostics = false

    public init() {}

    public var body: some View {
        @Bindable var state = appState

        NavigationStack {
            Form {
                Section("Server Endpoint") {
                    TextField(ConnectionSettings.placeholderURL, text: $state.settings.serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(size: 14, design: .monospaced))

                    HStack(spacing: 12) {
                        Button {
                            Task {
                                isTesting = true; testResult = nil
                                await appState.probeServer()
                                isTesting = false
                                testResult = appState.serverReachable ? (true, "Reachable (/healthz ok)") : (false, "Could not reach server")
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if isTesting { ProgressView().controlSize(.mini) }
                                Text("Test Connection")
                            }
                        }
                        .disabled(isTesting || appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if let res = testResult {
                            Label(res.text, systemImage: res.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(res.ok ? StudioPalette.inkLive : StudioPalette.inkError)
                        }
                    }

                    if appState.settings.isPlainHTTP {
                        Label(
                            appState.settings.isLocalHost
                                ? "Plain HTTP — credentials are unencrypted on your local network."
                                : "Plain HTTP to a non-local host — HTTPS is strongly recommended.",
                            systemImage: appState.settings.isLocalHost ? "lock.open" : "exclamationmark.triangle.fill"
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(appState.settings.isLocalHost ? Color.secondary : StudioPalette.inkInterval)
                    }
                }

                Section("Account (Keychain)") {
                    TextField("Username", text: $state.settings.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $state.passwordInput)
                    Button("Save & Reconnect") {
                        Task { await appState.signInAndLoad() }
                    }
                    .disabled(appState.isBusy || appState.passwordInput.isEmpty)
                    if appState.isAuthenticated {
                        Button("Sign Out", role: .destructive) {
                            Task { await appState.signOut() }
                        }
                    }
                }

                Section("Integrations (Optional MCP Token)") {
                    SecureField("MCP Bearer Token", text: $state.mcpTokenInput)
                        .font(.system(size: 13, design: .monospaced))
                    HStack {
                        if !appState.mcpTokenInput.isEmpty {
                            Button("Clear Token", role: .destructive) {
                                appState.mcpTokenInput = ""
                                KeychainStore.delete(serverURL: appState.settings.serverURL, kind: .mcpToken)
                            }
                        }
                        Spacer()
                        Button("Save Token & Sync") {
                            Task { await appState.signInAndLoad() }
                        }
                    }
                    HStack {
                        Text("HA Entities Loaded")
                        Spacer()
                        Text("\(appState.haEntities.count)").foregroundStyle(.secondary)
                        Button("Refresh") { Task { await appState.refreshHAEntities() } }
                    }
                }

                Section("Sync & Cache") {
                    Picker("Auto-Refresh", selection: $state.settings.refreshCadence) {
                        ForEach(RefreshCadence.allCases) { c in Text(c.displayName).tag(c) }
                    }
                    .onChange(of: state.settings.refreshCadence) { _, _ in appState.restartBackgroundLoops() }

                    Toggle("Live Event Stream (SSE)", isOn: $state.settings.liveEventsEnabled)
                        .onChange(of: state.settings.liveEventsEnabled) { _, _ in appState.restartBackgroundLoops() }

                    Button("Clear Local Cache") { appState.clearLocalCache() }
                }

                Section {
                    LabeledContent("Server Version", value: appState.serverVersion.map { "v\($0)" } ?? "Unknown")
                    LabeledContent("Auth Mode", value: appState.authModeLabel)
                    LabeledContent("MCP Token", value: appState.hasMCPTokenConfigured ? "Configured" : "Not set")
                    LabeledContent("Snapshot Cache", value: appState.hasCachedSnapshot ? "Active" : "Empty")
                    if let err = appState.lastError, !err.isEmpty {
                        LabeledContent("Last Error") {
                            Text(err).foregroundStyle(StudioPalette.inkError).lineLimit(2)
                        }
                    }
                    Button {
                        UIPasteboard.general.string = appState.diagnosticsSummary()
                        copiedDiagnostics = true
                        Task { try? await Task.sleep(for: .seconds(1.6)); copiedDiagnostics = false }
                    } label: {
                        Label(copiedDiagnostics ? "Copied Diagnostics" : "Copy Diagnostics", systemImage: copiedDiagnostics ? "checkmark" : "doc.on.doc")
                    }
                } header: {
                    Text("Diagnostics")
                } footer: {
                    Text("Excludes passwords and MCP tokens, but includes your server URL and last error — review before sharing publicly.")
                }

                Section("Appearance") {
                    Picker("Theme", selection: $state.settings.appearance) {
                        ForEach(AppearanceChoice.allCases) { c in Text(c.displayName).tag(c) }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
