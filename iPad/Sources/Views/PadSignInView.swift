import SwiftUI

public struct PadSignInView: View {
    @Environment(PadAppState.self) private var appState
    @State private var showAdvanced = false
    @State private var scanner = BonjourScanner()

    public init() {}

    public var body: some View {
        @Bindable var state = appState

        ZStack {
            StudioPalette.paperBackground.ignoresSafeArea()

            Canvas { ctx, size in
                let step: CGFloat = 32
                var y: CGFloat = step
                while y < size.height {
                    var x: CGFloat = step
                    while x < size.width {
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)),
                            with: .color(Color.primary.opacity(0.055))
                        )
                        x += step
                    }
                    y += step
                }
            }
            .ignoresSafeArea()

            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        mosaicMark
                            .frame(width: 74, height: 74)
                            .shadow(color: .black.opacity(0.16), radius: 14, y: 6)

                        Text("Tesserae Desk")
                            .font(.system(size: 32, weight: .bold, design: .rounded))

                        Text("Visual schedule, rotation, condition & live panel studio for your e-ink fleet.")
                            .font(.system(size: 14.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Text("Connect to Tesserae")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                            Spacer()
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(appState.serverReachable ? StudioPalette.inkLive : StudioPalette.inkPaused)
                                    .frame(width: 8, height: 8)
                                Text(appState.connectionStatusText)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Server URL")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.secondary)

                            TextField(ConnectionSettings.placeholderURL, text: $state.settings.serverURL)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 15, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .submitLabel(.next)

                            HStack(spacing: 10) {
                                Button {
                                    Task { await appState.probeServer() }
                                } label: {
                                    Label("Test", systemImage: "network")
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                }
                                .buttonStyle(.bordered)
                                .disabled(appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                Button {
                                    if scanner.isScanning { scanner.stopScanning() } else { scanner.startScanning() }
                                } label: {
                                    HStack(spacing: 6) {
                                        if scanner.isScanning {
                                            ProgressView().controlSize(.small)
                                        } else {
                                            Image(systemName: "dot.radiowaves.left.and.right")
                                        }
                                        Text(scanner.isScanning ? "Stop Scan" : "Scan LAN")
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                }
                                .buttonStyle(.bordered)
                            }

                            if !appState.settings.recentServerURLs.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        Text("Recent:")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.tertiary)
                                        ForEach(appState.settings.recentServerURLs, id: \.self) { recent in
                                            Button {
                                                appState.settings.serverURL = recent
                                                Task { await appState.probeServer() }
                                            } label: {
                                                Text(recent.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))
                                                    .font(.system(size: 12, design: .monospaced))
                                                    .padding(.horizontal, 11)
                                                    .padding(.vertical, 7)
                                                    .background(Capsule().fill(StudioPalette.elevatedSurface))
                                                    .overlay(Capsule().strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            if scanner.isScanning || !scanner.discovered.isEmpty || scanner.errorMessage != nil {
                                VStack(alignment: .leading, spacing: 6) {
                                    if let scanErr = scanner.errorMessage {
                                        Text(scanErr)
                                            .font(.system(size: 12))
                                            .foregroundStyle(StudioPalette.inkError)
                                    } else if scanner.discovered.isEmpty && scanner.isScanning {
                                        Text("Searching local network for _http._tcp services…")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("Discovered on LAN")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                        ForEach(scanner.discovered.prefix(6)) { server in
                                            Button {
                                                appState.settings.serverURL = server.url
                                                scanner.stopScanning()
                                                Task { await appState.probeServer() }
                                            } label: {
                                                HStack(spacing: 8) {
                                                    Image(systemName: server.isLikelyTesserae ? "star.fill" : "server.rack")
                                                        .foregroundStyle(server.isLikelyTesserae ? StudioPalette.inkLive : .secondary)
                                                    Text(server.name)
                                                        .font(.system(size: 13, weight: .medium))
                                                        .lineLimit(1)
                                                    if server.isLikelyTesserae {
                                                        Text("Tesserae").inkBadge(color: StudioPalette.inkLive)
                                                    }
                                                    Spacer()
                                                    Text(server.url.replacingOccurrences(of: "http://", with: ""))
                                                        .font(.system(size: 12, design: .monospaced))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 10)
                                                .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.elevatedSurface))
                                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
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

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Password (saved securely in Keychain)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            SecureField("Tesserae admin password", text: $state.passwordInput)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 15))
                                .submitLabel(.go)
                                .onSubmit {
                                    Task { await appState.signInAndLoad() }
                                }
                        }

                        DisclosureGroup("Optional: MCP Bearer Token & Username", isExpanded: $showAdvanced) {
                            VStack(alignment: .leading, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Username")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    TextField("tesserae", text: $state.settings.username)
                                        .textFieldStyle(.roundedBorder)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .font(.system(size: 14, design: .monospaced))
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("MCP Token (enables fallback page edits & hardware metadata)")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    SecureField("Optional Bearer token", text: $state.mcpTokenInput)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 14, design: .monospaced))
                                }
                            }
                            .padding(.top, 8)
                        }
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.secondary)

                        if let err = appState.lastError {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundStyle(StudioPalette.inkError)
                                Text(err)
                                    .font(.system(size: 13))
                                    .foregroundStyle(StudioPalette.inkError)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.inkError.opacity(0.08)))
                        }

                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) {
                                demoButton
                                signInButton
                            }
                            VStack(spacing: 10) {
                                signInButton
                                demoButton
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 540)
                    .studioCard(cornerRadius: 20)

                    Text("Edits you make stay staged locally until you tap Deploy.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.tertiary)
                }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onDisappear {
            scanner.stopScanning()
        }
    }

    private var demoButton: some View {
        Button {
            appState.enterDemoMode()
        } label: {
            Text("Preview with Demo Data")
                .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.bordered)
    }

    private var signInButton: some View {
        Button {
            Task { await appState.signInAndLoad() }
        } label: {
            HStack(spacing: 8) {
                if appState.isBusy { ProgressView().tint(.white) }
                Text("Sign In & Connect")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.borderedProminent)
        .tint(StudioPalette.inkCycle)
        .disabled(appState.isBusy || appState.passwordInput.isEmpty || appState.settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var mosaicMark: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(red: 0.14, green: 0.14, blue: 0.15))
            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                GridRow {
                    RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.96, green: 0.96, blue: 0.97))
                        .frame(width: 24, height: 24)
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkCycle)
                        .frame(width: 24, height: 24)
                }
                GridRow {
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkInterval)
                        .frame(width: 24, height: 24)
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkLive)
                        .frame(width: 24, height: 24)
                }
            }
        }
    }
}
