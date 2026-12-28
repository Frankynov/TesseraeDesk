import SwiftUI
import TesseraeCore

public struct SignInView: View {
    @Environment(AppState.self) private var appState
    @State private var showAdvanced = false
    @State private var scanner = BonjourScanner()

    public init() {}

    public var body: some View {
        @Bindable var state = appState

        ZStack {
            StudioPalette.paperBackground.ignoresSafeArea()

            VStack(spacing: 24) {
                // Mosaic brand mark
                VStack(spacing: 10) {
                    mosaicMark
                        .frame(width: 64, height: 64)
                        .shadow(color: .black.opacity(0.10), radius: 10, y: 4)

                    Text("Tesserae Desk")
                        .font(.system(size: 26, weight: .semibold))

                    Text("Schedule, rotations, conditions, and live panel management for your e-ink fleet.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }

                // Sign-in card
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Connect to Tesserae")
                            .font(.system(size: 13.5, weight: .semibold))
                        Spacer()
                        HStack(spacing: 5) {
                            Circle()
                                .fill(appState.serverReachable ? StudioPalette.inkLive : StudioPalette.inkPaused)
                                .frame(width: 7, height: 7)
                            Text(appState.connectionStatusText)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Server URL")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            TextField(ConnectionSettings.placeholderURL, text: $state.settings.serverURL)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 13, design: .monospaced))
                            Button("Test") {
                                Task { await appState.probeServer() }
                            }
                            .controlSize(.regular)
                            .disabled(appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button {
                                if scanner.isScanning {
                                    scanner.stopScanning()
                                } else {
                                    scanner.startScanning()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    if scanner.isScanning {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                    }
                                    Text(scanner.isScanning ? "Stop" : "Scan LAN")
                                }
                            }
                            .controlSize(.regular)
                        }

                        if !appState.settings.recentServerURLs.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    Text("Recent:")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.tertiary)
                                    ForEach(appState.settings.recentServerURLs, id: \.self) { recent in
                                        Button {
                                            appState.settings.serverURL = recent
                                            Task { await appState.probeServer() }
                                        } label: {
                                            Text(recent.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))
                                                .font(.system(size: 10.5, design: .monospaced))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(StudioPalette.elevatedSurface))
                                                .overlay(Capsule().strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        if scanner.isScanning || !scanner.discovered.isEmpty || scanner.errorMessage != nil {
                            VStack(alignment: .leading, spacing: 5) {
                                if let scanErr = scanner.errorMessage {
                                    Text(scanErr)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(StudioPalette.inkError)
                                } else if scanner.discovered.isEmpty && scanner.isScanning {
                                    Text("Searching local network for _http._tcp services…")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Discovered on LAN")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    ForEach(scanner.discovered.prefix(6)) { server in
                                        Button {
                                            appState.settings.serverURL = server.url
                                            scanner.stopScanning()
                                            Task { await appState.probeServer() }
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: server.isLikelyTesserae ? "star.fill" : "server.rack")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(server.isLikelyTesserae ? StudioPalette.inkLive : .secondary)
                                                Text(server.name)
                                                    .font(.system(size: 11, weight: .medium))
                                                    .lineLimit(1)
                                                if server.isLikelyTesserae {
                                                    Text("Tesserae").inkBadge(color: StudioPalette.inkLive)
                                                }
                                                Spacer()
                                                Text(server.url.replacingOccurrences(of: "http://", with: ""))
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .foregroundStyle(.secondary)
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(StudioPalette.elevatedSurface))
                                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.top, 2)
                        } else if appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("Enter your Tesserae server URL or scan your local network.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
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

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Password (saved securely in macOS Keychain)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        SecureField("Tesserae admin password", text: $state.passwordInput)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                Task { await appState.signInAndLoad() }
                            }
                    }

                    DisclosureGroup("Optional: MCP Bearer Token & Username", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Username")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField("tesserae", text: $state.settings.username)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12, design: .monospaced))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("MCP Token (enables fallback page edits & full hardware metadata)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                SecureField("Optional Bearer token from Tesserae Agent page", text: $state.mcpTokenInput)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12, design: .monospaced))
                            }
                        }
                        .padding(.top, 6)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                    if let err = appState.lastError {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(StudioPalette.inkError)
                            Text(err)
                                .font(.system(size: 12))
                                .foregroundStyle(StudioPalette.inkError)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.inkError.opacity(0.08)))
                    }

                    HStack(spacing: 10) {
                        Button {
                            appState.enterDemoMode()
                        } label: {
                            Text("Preview with Demo Data")
                                .frame(maxWidth: .infinity)
                        }
                        .controlSize(.large)

                        Button {
                            Task { await appState.signInAndLoad() }
                        } label: {
                            HStack(spacing: 6) {
                                if appState.isBusy {
                                    ProgressView().controlSize(.small)
                                }
                                Text("Sign In & Connect")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(appState.isBusy || appState.passwordInput.isEmpty || appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(22)
                .frame(width: 480)
                .studioCard(cornerRadius: 12)

                Text("Changes you make in Tesserae Desk stay staged locally until you press Deploy.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(40)
        }
        .onDisappear {
            scanner.stopScanning()
        }
    }

    private var mosaicMark: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.14, green: 0.14, blue: 0.15))
            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                GridRow {
                    RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.96, green: 0.96, blue: 0.97))
                        .frame(width: 22, height: 22)
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkCycle)
                        .frame(width: 22, height: 22)
                }
                GridRow {
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkInterval)
                        .frame(width: 22, height: 22)
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkLive)
                        .frame(width: 22, height: 22)
                }
            }
        }
    }
}
