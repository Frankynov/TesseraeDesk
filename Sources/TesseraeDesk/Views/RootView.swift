import SwiftUI
import TesseraeCore

public struct RootView: View {
    @Environment(AppState.self) private var appState

    public init() {}

    public var body: some View {
        @Bindable var state = appState

        ZStack(alignment: .bottom) {
            if appState.isBootstrapping && !appState.hasCachedSnapshot {
                connectingSplash
            } else if !appState.isAuthenticated {
                SignInView()
            } else {
                NavigationSplitView {
                    sidebarContent
                        .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 300)
                } detail: {
                    detailContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(StudioPalette.paperBackground)
                        .navigationTitle(toolbarTitle)
                        .navigationSubtitle(toolbarSubtitle)
                }
                .toolbar {
                    toolbarContent
                }
                .task(id: appState.selection) {
                    await appState.refreshSection(appState.selection)
                }
            }

            // Toast notification banner
            if let toast = appState.toast {
                HStack(spacing: 8) {
                    Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(toast.isError ? StudioPalette.inkError : StudioPalette.inkLive)
                    Text(toast.text)
                        .font(.system(size: 12.5, weight: .medium))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule(style: .continuous))
                .overlay(Capsule().strokeBorder(StudioPalette.hairline, lineWidth: 0.8))
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $state.editingLineup, onDismiss: {
            Task { await appState.refreshSection(appState.selection, force: true) }
        }) { draft in
            LineupEditorSheet(initial: draft)
                .environment(appState)
                .frame(minWidth: 780, minHeight: 620)
        }
        .sheet(isPresented: $state.showNewLineupSheet, onDismiss: {
            Task { await appState.refreshSection(appState.selection, force: true) }
        }) {
            NewLineupSheet(defaultDisplayId: appState.newLineupDefaultDisplayId)
                .environment(appState)
                .frame(width: 600, height: 640)
        }
        .sheet(isPresented: $state.showDeploySheet, onDismiss: {
            Task { await appState.refreshViewOnly() }
        }) {
            DeployReviewSheet()
                .environment(appState)
                .frame(minWidth: 640, minHeight: 460)
        }
        .confirmationDialog(
            "Dashboard Bound to Another Display",
            isPresented: Binding(
                get: { appState.pendingBindConsent != nil },
                set: { if !$0 { appState.pendingBindConsent = nil } }
            ),
            presenting: appState.pendingBindConsent
        ) { consent in
            Button("Share with this display too (keep existing)") {
                let id = consent.change.lineupId
                appState.pendingBindConsent = nil
                Task { await appState.deployAll(consentFor: id, consentMode: .bindAlso) }
            }
            Button("Move to this display only", role: .destructive) {
                let id = consent.change.lineupId
                appState.pendingBindConsent = nil
                Task { await appState.deployAll(consentFor: id, consentMode: .bindPages) }
            }
            Button("Cancel", role: .cancel) {
                appState.pendingBindConsent = nil
            }
        } message: { consent in
            Text(consent.message)
        }
    }

    // MARK: - Sidebar

    private var sidebarContent: some View {
        @Bindable var state = appState

        return List(selection: $state.selection) {
            Section("Workspace") {
                Label("Fleet Overview", systemImage: "square.grid.2x2")
                    .tag(SidebarDestination.overview)

                HStack {
                    Label("Lineups", systemImage: "calendar.day.timeline.left")
                    Spacer()
                    if appState.isRefreshingLineups {
                        ProgressView().controlSize(.mini)
                    } else if appState.staging.pendingCount > 0 {
                        Text("\(appState.staging.pendingCount)")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(StudioPalette.inkPending))
                            .foregroundStyle(.white)
                    } else {
                        Text("\(appState.allLineups.count)")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarDestination.lineups)

                HStack {
                    Label("Dashboards", systemImage: "rectangle.3.group")
                    Spacer()
                    if appState.isRefreshingLineups {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text("\(appState.dashboards.count)")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarDestination.dashboards)

                HStack {
                    Label("Rules & Conditions", systemImage: "checklist")
                    Spacer()
                    let ruleCount = appState.allLineups.reduce(0) { $0 + $1.totalConditionCount }
                    if appState.isRefreshingEntities {
                        ProgressView().controlSize(.mini)
                    } else if ruleCount > 0 {
                        Text("\(ruleCount)")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarDestination.conditions)

                HStack {
                    Label("Activity Log", systemImage: "waveform.path.ecg")
                    Spacer()
                    if appState.sseConnected {
                        Circle()
                            .fill(StudioPalette.inkLive)
                            .frame(width: 6, height: 6)
                    }
                }
                .tag(SidebarDestination.activity)

                Label("Presets", systemImage: "tray.full")
                    .tag(SidebarDestination.presets)
            }

            Section("Displays (\(appState.displays.count))") {
                ForEach(appState.displays) { display in
                    let hasPending = appState.stagedChanges.contains { $0.deviceIds.contains(display.id) }
                    let bat = appState.batteryByDevice[display.id]?.latestPercent
                    let hb = appState.heartbeatStatus(for: display)
                    let sync = appState.syncStatus(for: display)
                    let syncColor: Color = switch sync.kind {
                    case .inSync: StudioPalette.inkLive
                    case .queued: StudioPalette.inkCycle
                    case .manualOverride: StudioPalette.inkManual
                    case .held: StudioPalette.inkInterval
                    }
                    let dotColor: Color = hb.health == .offline
                        ? StudioPalette.inkError
                        : (hb.health == .stale ? StudioPalette.inkInterval : StudioPalette.colorForStatus(display.link.state))
                    HStack(spacing: 8) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7.5, height: 7.5)
                            .help(hb.detail.isEmpty ? display.link.label : hb.detail)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(display.name)
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)
                            if hb.isWarning {
                                Text(hb.summary)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval)
                                    .lineLimit(1)
                            } else if sync.isActionable {
                                Text(sync.shortBadgeLabel)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(syncColor)
                                    .lineLimit(1)
                            } else {
                                Text(display.sizeLabel)
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if hb.isWarning {
                            Image(systemName: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle")
                                .font(.system(size: 10.5))
                                .foregroundStyle(hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval)
                                .help(hb.detail)
                        }
                        if hasPending {
                            Circle()
                                .fill(StudioPalette.inkPending)
                                .frame(width: 6, height: 6)
                                .help("Has staged edits waiting for Deploy")
                        }
                        if let bat {
                            Text("\(Int(bat.rounded()))%")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(bat < 20 ? StudioPalette.inkError : .secondary)
                        }
                    }
                    .tag(SidebarDestination.display(display.id))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Divider()
                HStack(spacing: 8) {
                    Circle()
                        .fill(appState.isDemoMode ? StudioPalette.inkPending : (appState.serverReachable ? StudioPalette.inkLive : StudioPalette.inkError))
                        .frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(appState.isDemoMode ? "Demo Mode" : appState.settings.serverURL.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                        Text(appState.connectionStatusText)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    SettingsLink {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12.5))
                    }
                    .buttonStyle(.borderless)
                    .help("Settings (⌘,)")
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
            .background(.ultraThinMaterial)
        }
    }

    // MARK: - Detail Switcher

    @ViewBuilder
    private var detailContent: some View {
        switch appState.selection {
        case .overview:
            FleetOverviewView()
        case .lineups:
            LineupsListView()
        case .dashboards:
            DashboardsGalleryView()
        case .conditions:
            ConditionsHubView()
        case .activity:
            ActivityLogView()
        case .presets:
            PresetsView()
        case .display(let id):
            if let display = appState.displayMap[id] {
                DisplayDetailView(display: display)
            } else {
                ContentUnavailableView("Display Not Found", systemImage: "display.trianglebadge.exclamationmark")
            }
        }
    }

    // MARK: - Connecting Splash (prevents login flash when Keychain already holds credentials)

    private var connectingSplash: some View {
        ZStack {
            StudioPalette.paperBackground.ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(red: 0.14, green: 0.14, blue: 0.15))
                    Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                        GridRow {
                            RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.96, green: 0.96, blue: 0.97))
                                .frame(width: 18, height: 18)
                            RoundedRectangle(cornerRadius: 3).fill(StudioPalette.inkCycle)
                                .frame(width: 18, height: 18)
                        }
                        GridRow {
                            RoundedRectangle(cornerRadius: 3).fill(StudioPalette.inkInterval)
                                .frame(width: 18, height: 18)
                            RoundedRectangle(cornerRadius: 3).fill(StudioPalette.inkLive)
                                .frame(width: 18, height: 18)
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .shadow(color: .black.opacity(0.14), radius: 12, y: 5)

                Text("Tesserae Desk")
                    .font(.system(size: 20, weight: .semibold))

                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Connecting to \(appState.settings.serverURL.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                Task { await appState.refreshAll(keepLocalChanges: true) }
            } label: {
                if appState.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 16, height: 16)
                } else {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }
            .disabled(appState.isRefreshing)
            .help("Refresh live status (⌘R)")

            Button {
                appState.newLineupDefaultDisplayId = {
                    if case .display(let id) = appState.selection { return id }
                    return nil
                }()
                appState.showNewLineupSheet = true
            } label: {
                Label("New Lineup", systemImage: "plus")
            }
            .help("Stage a new lineup (⌘N)")

            if appState.staging.hasPendingChanges {
                Button("Discard") {
                    appState.discardAllChanges()
                }

                Button {
                    appState.showDeploySheet = true
                } label: {
                    Label("Deploy \(appState.staging.pendingCount)", systemImage: appState.errorIssueCount > 0 ? "exclamationmark.triangle" : "paperplane")
                }
                .buttonStyle(.borderedProminent)
                .tint(appState.errorIssueCount > 0 ? StudioPalette.inkError : StudioPalette.inkPending)
                .help("Review staged changes and deploy to Tesserae (⌘⇧D)")
            } else {
                Button {
                    appState.showDeploySheet = true
                } label: {
                    Label("Deploy", systemImage: "paperplane")
                }
                .disabled(true)
                .help("No staged changes to deploy")
            }
        }
    }

    private var toolbarSubtitle: String {
        var parts: [String] = []
        if appState.isDemoMode { parts.append("Demo Mode") }
        if let last = appState.lastSyncedAt {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            parts.append("Synced \(f.string(from: last))")
        }
        if appState.isRefreshing {
            parts.append("Refreshing…")
        } else if appState.staging.hasPendingChanges {
            parts.append("\(appState.staging.pendingCount) staged")
        }
        return parts.joined(separator: " · ")
    }

    private var toolbarTitle: String {
        switch appState.selection {
        case .overview: "Fleet Overview"
        case .lineups: "Lineups"
        case .dashboards: "Dashboards"
        case .conditions: "Rules & Conditions"
        case .activity: "Activity Log"
        case .presets: "Presets"
        case .display(let id): appState.displayMap[id]?.name ?? id
        }
    }
}
