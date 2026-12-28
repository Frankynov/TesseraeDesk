import SwiftUI

private enum CompactTab: Hashable {
    case fleet
    case lineups
    case dashboards
    case panels
    case more
}

public struct PadRootView: View {
    @Environment(PadAppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var compactTab: CompactTab = .fleet

    public init() {}

    public var body: some View {
        @Bindable var state = appState

        ZStack(alignment: .bottom) {
            if appState.isBootstrapping && !appState.hasCachedSnapshot {
                connectingSplash
            } else if !appState.isAuthenticated {
                PadSignInView()
            } else if sizeClass == .compact {
                compactTabInterface
            } else {
                regularSplitInterface
            }

            if let toast = appState.toast {
                HStack(spacing: 9) {
                    Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(toast.isError ? StudioPalette.inkError : StudioPalette.inkLive)
                    Text(toast.text)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.regularMaterial, in: Capsule(style: .continuous))
                .overlay(Capsule().strokeBorder(StudioPalette.hairline, lineWidth: 0.8))
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .padding(.horizontal, 18)
                .padding(.bottom, sizeClass == .compact ? 88 : 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $state.editingLineup, onDismiss: {
            if let sel = appState.selection {
                Task { await appState.refreshSection(sel, force: true) }
            }
        }) { draft in
            PadLineupEditorSheet(initial: draft)
                .environment(appState)
        }
        .sheet(isPresented: $state.showNewLineupSheet, onDismiss: {
            if let sel = appState.selection {
                Task { await appState.refreshSection(sel, force: true) }
            }
        }) {
            PadNewLineupSheet(defaultDisplayId: appState.newLineupDefaultDisplayId)
                .environment(appState)
        }
        .sheet(isPresented: $state.showDeploySheet, onDismiss: {
            Task { await appState.refreshViewOnly() }
        }) {
            PadDeployReviewSheet()
                .environment(appState)
        }
        .sheet(isPresented: $state.showSettingsSheet) {
            PadSettingsSheet()
                .environment(appState)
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
        .onChange(of: appState.selection) { _, newSel in
            // If a panel card inside Fleet Overview is tapped on iPhone, switch straight to the Panels tab!
            if sizeClass == .compact, case .display = newSel {
                compactTab = .panels
            }
        }
    }

    // MARK: - iPhone Native Tab Bar Navigation

    private var compactTabInterface: some View {
        TabView(selection: $compactTab) {
            NavigationStack {
                PadFleetOverviewView()
                    .background(StudioPalette.paperBackground)
                    .navigationTitle("Fleet")
                    .navigationSubtitle(compactSubtitle)
                    .toolbar { compactToolbar }
            }
            .tabItem { Label("Fleet", systemImage: "square.grid.2x2") }
            .tag(CompactTab.fleet)
            .task { await appState.refreshSection(.overview) }

            NavigationStack {
                PadLineupsView()
                    .background(StudioPalette.paperBackground)
                    .navigationTitle("Lineups")
                    .toolbar { compactToolbar }
            }
            .tabItem { Label("Lineups", systemImage: "calendar.day.timeline.left") }
            .badge(appState.staging.pendingCount)
            .tag(CompactTab.lineups)
            .task { await appState.refreshSection(.lineups) }

            NavigationStack {
                PadDashboardsView()
                    .background(StudioPalette.paperBackground)
                    .navigationTitle("Dashboards")
                    .toolbar { compactToolbar }
            }
            .tabItem { Label("Dashboards", systemImage: "rectangle.3.group") }
            .tag(CompactTab.dashboards)
            .task { await appState.refreshSection(.dashboards) }

            NavigationStack {
                compactPanelsList
                    .navigationTitle("Panels")
                    .toolbar { compactToolbar }
            }
            .tabItem { Label("Panels", systemImage: "display") }
            .badge(stalePanelCount)
            .tag(CompactTab.panels)

            NavigationStack {
                compactMoreList
                    .navigationTitle("More")
                    .toolbar { compactToolbar }
            }
            .tabItem { Label("More", systemImage: "ellipsis.circle") }
            .tag(CompactTab.more)
        }
        .tint(StudioPalette.inkCycle)
    }

    private var stalePanelCount: Int {
        appState.displays.filter { appState.heartbeatStatus(for: $0).isWarning }.count
    }

    private var compactSubtitle: String {
        if appState.isDemoMode { return "Demo Mode" }
        if appState.isRefreshing { return "Refreshing…" }
        if let last = appState.lastSyncedAt {
            let f = DateFormatter(); f.dateFormat = "HH:mm"
            return "Synced \(f.string(from: last))"
        }
        return ""
    }

    private var compactPanelsList: some View {
        List {
            ForEach(appState.displays) { display in
                NavigationLink {
                    PadDisplayDetailView(display: display)
                        .background(StudioPalette.paperBackground)
                        .navigationTitle(display.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { compactToolbar }
                        .task { await appState.refreshSection(.display(display.id)) }
                } label: {
                    displayListRow(display)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(StudioPalette.paperBackground)
        .refreshable {
            await appState.refreshAll(keepLocalChanges: true)
        }
        .navigationDestination(isPresented: Binding(
            get: {
                if sizeClass == .compact, case .display = appState.selection { return true }
                return false
            },
            set: { if !$0 { appState.selection = .overview } }
        )) {
            if case .display(let id) = appState.selection, let display = appState.displayMap[id] {
                PadDisplayDetailView(display: display)
                    .background(StudioPalette.paperBackground)
                    .navigationTitle(display.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { compactToolbar }
                    .task { await appState.refreshSection(.display(id)) }
            }
        }
    }

    private var compactMoreList: some View {
        List {
            Section("Workspace") {
                NavigationLink {
                    PadConditionsView()
                        .background(StudioPalette.paperBackground)
                        .navigationTitle("Rules & Conditions")
                        .navigationBarTitleDisplayMode(.inline)
                        .task { await appState.refreshSection(.conditions) }
                } label: {
                    HStack {
                        Label("Rules & Conditions", systemImage: "slider.horizontal.2.square.on.square")
                        Spacer()
                        let ruleCount = appState.allLineups.reduce(0) { $0 + $1.totalConditionCount }
                        if ruleCount > 0 {
                            Text("\(ruleCount)").foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink {
                    PadActivityLogView()
                        .background(StudioPalette.paperBackground)
                        .navigationTitle("Activity Log")
                        .navigationBarTitleDisplayMode(.inline)
                        .task { await appState.refreshSection(.activity) }
                } label: {
                    HStack {
                        Label("Activity Log", systemImage: "waveform.path.ecg")
                        Spacer()
                        if appState.sseConnected {
                            Circle().fill(StudioPalette.inkLive).frame(width: 8, height: 8)
                        }
                    }
                }

                NavigationLink {
                    PadPresetsView()
                        .background(StudioPalette.paperBackground)
                        .navigationTitle("Presets")
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    HStack {
                        Label("Presets", systemImage: "tray.full")
                        Spacer()
                        if !appState.presets.isEmpty {
                            Text("\(appState.presets.count)").foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Connection") {
                HStack(spacing: 10) {
                    Circle()
                        .fill(appState.isDemoMode ? StudioPalette.inkPending : (appState.serverReachable ? StudioPalette.inkLive : StudioPalette.inkError))
                        .frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.isDemoMode ? "Demo Mode" : appState.settings.serverURL.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))
                            .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            .lineLimit(1)
                        Text(appState.connectionStatusText)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }

                Button {
                    appState.showSettingsSheet = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(StudioPalette.paperBackground)
    }

    @ToolbarContentBuilder
    private var compactToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if appState.staging.hasPendingChanges {
                Button {
                    appState.showDeploySheet = true
                } label: {
                    Label("Deploy \(appState.staging.pendingCount)", systemImage: appState.errorIssueCount > 0 ? "exclamationmark.triangle.fill" : "paperplane.fill")
                }
                .tint(appState.errorIssueCount > 0 ? StudioPalette.inkError : StudioPalette.inkPending)
            }

            Button {
                appState.newLineupDefaultDisplayId = {
                    if case .display(let id) = appState.selection { return id }
                    return nil
                }()
                appState.showNewLineupSheet = true
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("New Lineup")
        }
    }

    // MARK: - iPad Regular Split View Navigation

    private var regularSplitInterface: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarContent
                .navigationTitle("Tesserae Desk")
                .navigationSplitViewColumnWidth(min: 235, ideal: 260, max: 300)
        } detail: {
            NavigationStack {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(StudioPalette.paperBackground)
                    .navigationTitle(toolbarTitle)
                    .navigationSubtitle(toolbarSubtitle)
                    .toolbar {
                        toolbarContent
                    }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .task(id: appState.selection) {
            if let sel = appState.selection {
                await appState.refreshSection(sel)
            }
        }
    }

    // MARK: - Sidebar (iPad)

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
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(StudioPalette.inkPending))
                            .foregroundStyle(.white)
                    } else {
                        Text("\(appState.allLineups.count)")
                            .font(.system(size: 12, design: .rounded))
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
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarDestination.dashboards)

                HStack {
                    Label("Rules & Conditions", systemImage: "slider.horizontal.2.square.on.square")
                    Spacer()
                    let ruleCount = appState.allLineups.reduce(0) { $0 + $1.totalConditionCount }
                    if appState.isRefreshingEntities {
                        ProgressView().controlSize(.mini)
                    } else if ruleCount > 0 {
                        Text("\(ruleCount)")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(SidebarDestination.conditions)

                HStack {
                    Label("Activity Log", systemImage: "waveform.path.ecg")
                    Spacer()
                    if appState.sseConnected {
                        Circle().fill(StudioPalette.inkLive).frame(width: 7, height: 7)
                    }
                }
                .tag(SidebarDestination.activity)

                Label("Presets", systemImage: "tray.full")
                    .tag(SidebarDestination.presets)
            }

            Section("Displays (\(appState.displays.count))") {
                ForEach(appState.displays) { display in
                    displayListRow(display)
                        .tag(SidebarDestination.display(display.id))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Divider()
                HStack(spacing: 10) {
                    Circle()
                        .fill(appState.isDemoMode ? StudioPalette.inkPending : (appState.serverReachable ? StudioPalette.inkLive : StudioPalette.inkError))
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(appState.isDemoMode ? "Demo Mode" : appState.settings.serverURL.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .lineLimit(1)
                        Text(appState.connectionStatusText)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        appState.showSettingsSheet = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17))
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Settings")
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
            }
            .background(.ultraThinMaterial)
        }
    }

    private func displayListRow(_ display: DisplayView) -> some View {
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
        return HStack(spacing: 10) {
            Circle().fill(dotColor).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(display.name)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                if hb.isWarning {
                    Text(hb.summary)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval)
                        .lineLimit(1)
                } else if sync.isActionable {
                    Text(sync.shortBadgeLabel)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(syncColor)
                        .lineLimit(1)
                } else {
                    Text(display.sizeLabel)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if hb.isWarning {
                Image(systemName: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval)
            }
            if hasPending {
                Circle().fill(StudioPalette.inkPending).frame(width: 6.5, height: 6.5)
            }
            if let bat {
                Text("\(Int(bat.rounded()))%")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(bat < 20 ? StudioPalette.inkError : .secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Detail Switcher (iPad)

    @ViewBuilder
    private var detailContent: some View {
        switch appState.selection ?? .overview {
        case .overview:
            PadFleetOverviewView()
        case .lineups:
            PadLineupsView()
        case .dashboards:
            PadDashboardsView()
        case .conditions:
            PadConditionsView()
        case .activity:
            PadActivityLogView()
        case .presets:
            PadPresetsView()
        case .display(let id):
            if let display = appState.displayMap[id] {
                PadDisplayDetailView(display: display)
            } else {
                ContentUnavailableView("Display Not Found", systemImage: "display.trianglebadge.exclamationmark")
            }
        }
    }

    // MARK: - Splash

    private var connectingSplash: some View {
        ZStack {
            StudioPalette.paperBackground.ignoresSafeArea()
            VStack(spacing: 16) {
                mosaicMark(size: 64)
                Text("Tesserae Desk")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Connecting to \(appState.settings.serverURL.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: ""))…")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(24)
        }
    }

    private func mosaicMark(size: CGFloat) -> some View {
        let tile = size * 0.34
        return ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(Color(red: 0.14, green: 0.14, blue: 0.15))
            Grid(horizontalSpacing: size * 0.07, verticalSpacing: size * 0.07) {
                GridRow {
                    RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.96, green: 0.96, blue: 0.97))
                        .frame(width: tile, height: tile)
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkCycle)
                        .frame(width: tile, height: tile)
                }
                GridRow {
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkInterval)
                        .frame(width: tile, height: tile)
                    RoundedRectangle(cornerRadius: 4).fill(StudioPalette.inkLive)
                        .frame(width: tile, height: tile)
                }
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
    }

    // MARK: - Toolbar (iPad)

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                Task { await appState.refreshAll(keepLocalChanges: true) }
            } label: {
                if appState.isRefreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }
            .disabled(appState.isRefreshing)

            Button {
                appState.newLineupDefaultDisplayId = {
                    if case .display(let id) = appState.selection { return id }
                    return nil
                }()
                appState.showNewLineupSheet = true
            } label: {
                Label("New Lineup", systemImage: "plus")
            }

            if appState.staging.hasPendingChanges {
                Button {
                    appState.showDeploySheet = true
                } label: {
                    Label("Deploy \(appState.staging.pendingCount)", systemImage: appState.errorIssueCount > 0 ? "exclamationmark.triangle.fill" : "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(appState.errorIssueCount > 0 ? StudioPalette.inkError : StudioPalette.inkPending)
            } else {
                Button {
                    appState.showDeploySheet = true
                } label: {
                    Label("Deploy", systemImage: "paperplane")
                }
                .disabled(true)
            }
        }
    }

    private var toolbarTitle: String {
        switch appState.selection ?? .overview {
        case .overview: "Fleet Overview"
        case .lineups: "Lineups"
        case .dashboards: "Dashboards"
        case .conditions: "Rules & Conditions"
        case .activity: "Activity Log"
        case .presets: "Presets"
        case .display(let id): appState.displayMap[id]?.name ?? id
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
}
