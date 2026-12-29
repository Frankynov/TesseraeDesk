import SwiftUI
import Observation
import AppKit
import ImageIO
import TesseraeCore

public enum SidebarDestination: Hashable, Identifiable {
    case overview
    case lineups
    case dashboards
    case conditions
    case activity
    case presets
    case display(String)

    public var id: String {
        switch self {
        case .overview: "overview"
        case .lineups: "lineups"
        case .dashboards: "dashboards"
        case .conditions: "conditions"
        case .activity: "activity"
        case .presets: "presets"
        case .display(let id): "display:\(id)"
        }
    }
}

public struct ToastMessage: Identifiable, Equatable {
    public let id = UUID()
    public let text: String
    public let isError: Bool
}

public struct PendingBindConsent: Identifiable {
    public let id = UUID()
    public let change: StagedChange
    public let message: String
    public let pageIds: [String]
}

@Observable
@MainActor
public final class AppState {
    // MARK: - Settings & Auth
    public var settings: ConnectionSettings {
        didSet { saveSettings() }
    }
    public var passwordInput: String = ""
    public var mcpTokenInput: String = ""
    public var isBootstrapping: Bool = false
    public var isAuthenticated: Bool = false
    public var hasLiveSession: Bool = false
    public var isDemoMode: Bool = false
    public var hasCachedSnapshot: Bool = false
    public var sessionRevision: Int = 0
    public var serverVersion: String?
    public var connectionStatusText: String = "Checking server…"
    public var serverReachable: Bool = false
    public var isBusy: Bool = false
    public var isRefreshingView: Bool = false
    public var isRefreshingLineups: Bool = false
    public var isRefreshingBatteries: Bool = false
    public var isRefreshingEntities: Bool = false
    public var isRefreshingEvents: Bool = false
    public var batteryWindow: BatteryWindow = .days7
    public var isLoadingLineups: Bool = false
    public var isDeploying: Bool = false
    public var deployProgressText: String = ""
    public var lastSyncedAt: Date?
    public var lastLineupsSyncAt: Date?
    public var lastEntitiesSyncAt: Date?
    public var lastBatteriesSyncAt: Date?
    public var lastError: String?

    public var isRefreshing: Bool {
        isRefreshingView || isRefreshingLineups || isRefreshingBatteries || isRefreshingEntities || isRefreshingEvents
    }

    // MARK: - Navigation & Sheets
    public var selection: SidebarDestination = .overview
    public var selectedDayOffset: Int = 0
    public var editingLineup: EditableLineup?
    public var showNewLineupSheet: Bool = false
    public var newLineupDefaultDisplayId: String?
    public var showDeploySheet: Bool = false
    public var pendingBindConsent: PendingBindConsent?
    public var toast: ToastMessage?

    // MARK: - Live Server Data
    public var viewPayload: LineupsViewPayload?
    public var dashboards: [DashboardSummary] = []
    public var entityNames: [String: String] = [:]
    public var haEntities: [HAEntityOption] = []
    public var hardwareInfoByDevice: [String: DeviceHardwareInfo] = [:]
    public var firmwareRows: [DeviceFirmwareStatus] = []
    public var batteryByDevice: [String: BatterySeriesResponse] = [:]
    public var events: [ServerEvent] = []
    public var sseConnected: Bool = false
    @ObservationIgnored private var lastFirmwareSyncAt: Date?

    // MARK: - Staged Editing & Presets
    public var staging = StagingEngine()
    public var presets: [LineupPreset] = []

    // MARK: - Private Infrastructure
    public let client: TesseraeClient
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var sseTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var imageCache: [String: NSImage] = [:]
    private static let settingsKey = "com.franky.tesseraedesk.settings"

    public init() {
        let loadedSettings = Self.loadSettings()
        self.settings = loadedSettings
        let savedPw = KeychainStore.load(serverURL: loadedSettings.serverURL, kind: .password) ?? ""
        let savedToken = KeychainStore.load(serverURL: loadedSettings.serverURL, kind: .mcpToken) ?? ""
        self.passwordInput = savedPw
        self.mcpTokenInput = savedToken
        self.client = TesseraeClient(
            serverURL: loadedSettings.serverURL,
            username: loadedSettings.username,
            password: savedPw,
            mcpToken: savedToken
        )
        self.presets = PresetStore.load()

        // Hydrate immediately from last-known local snapshot so launch is instant with zero 4-5s blank/loading screen!
        if !savedPw.isEmpty, let cached = SnapshotCache.load(forServerURL: loadedSettings.serverURL) {
            self.viewPayload = cached.viewPayload
            self.dashboards = cached.dashboards
            self.entityNames = cached.entityNames
            self.batteryByDevice = cached.batteryByDevice
            self.staging = StagingEngine(baseline: cached.lineups)
            self.lastSyncedAt = cached.savedAt
            self.hasCachedSnapshot = true
            self.isAuthenticated = true
            self.isBootstrapping = false
            self.isLoadingLineups = cached.lineups.isEmpty
            self.connectionStatusText = "Refreshing…"
        } else {
            self.isBootstrapping = !savedPw.isEmpty
        }
    }

    // MARK: - Derived Conveniences

    public var displays: [DisplayView] {
        viewPayload?.displays ?? []
    }

    public var displayMap: [String: DisplayView] {
        Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0) })
    }

    public var displayNamesMap: [String: String] {
        Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0.name) })
    }

    public var dashboardMap: [String: DashboardSummary] {
        Dictionary(uniqueKeysWithValues: dashboards.map { ($0.id, $0) })
    }

    public var allLineups: [EditableLineup] {
        staging.allActiveDrafts
    }

    public var stagedChanges: [StagedChange] {
        staging.stagedChanges
    }

    public var validationIssues: [ValidationIssue] {
        let pauses = Dictionary(uniqueKeysWithValues: displays.compactMap { d in
            d.pause.map { (d.id, $0) }
        })
        return ScheduleConflictChecker.validate(
            lineups: allLineups,
            dashboards: dashboardMap,
            displayNames: displayNamesMap,
            displayPauses: pauses
        )
    }

    public var errorIssueCount: Int {
        validationIssues.filter { $0.severity == .error }.count
    }

    public var selectedWeekdayIndex: Int {
        let base = TimelineMath.currentWeekdayIndex(timeZoneIdentifier: viewPayload?.now.tz)
        return ((base + selectedDayOffset) % 7 + 7) % 7
    }

    public var preferredColorScheme: ColorScheme? {
        switch settings.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    public func lineups(forDisplay deviceId: String) -> [EditableLineup] {
        allLineups.filter { $0.deviceIds.contains(deviceId) }
    }

    public func heartbeatStatus(for display: DisplayView) -> HeartbeatStatus {
        let batDate = batteryByDevice[display.id]?.series.last?.date
        let eventDate = events.first {
            $0.target == display.id && ["device", "telemetry", "touch"].contains($0.type.lowercased())
        }?.date
        let latest = [batDate, eventDate].compactMap { $0 }.max()
        return HeartbeatStatus.evaluate(display: display, lastTelemetryDate: latest)
    }

    public func firmwareStatus(for display: DisplayView) -> DeviceFirmwareStatus? {
        if let exact = firmwareRows.first(where: { $0.matchesId(display.id) }) {
            return exact
        }
        if let byName = firmwareRows.first(where: { $0.deviceName.caseInsensitiveCompare(display.name) == .orderedSame }) {
            return byName
        }
        if let fw = hardwareInfoByDevice[display.id]?.firmwareVersion, !fw.isEmpty {
            return DeviceFirmwareStatus(deviceId: display.id, deviceName: display.name, installedVersion: fw, status: "current")
        }
        return nil
    }

    public func syncStatus(for display: DisplayView) -> DisplaySyncStatus {
        DisplaySyncStatus.evaluate(display: display, activeLineups: lineups(forDisplay: display.id))
    }

    public func lineupSummary(for deckId: String) -> LineupSummary? {
        for d in displays {
            if let hit = d.lineups.first(where: { $0.id == deckId }) { return hit }
        }
        return viewPayload?.unassigned.first(where: { $0.id == deckId })
    }

    // MARK: - Startup & Connection

    public func bootstrap() async {
        defer { isBootstrapping = false }
        let normalized = ConnectionSettings.normalize(settings.serverURL)
        if normalized.isEmpty {
            serverReachable = false
            connectionStatusText = "Enter server URL"
            return
        }
        await probeServer()
        if !passwordInput.isEmpty && serverReachable {
            await signInAndLoad(silent: true)
        } else if serverReachable {
            connectionStatusText = "Server online · Sign in"
        } else if hasCachedSnapshot {
            connectionStatusText = "Offline (cached)"
        }
    }

    public func probeServer() async {
        let normalized = ConnectionSettings.normalize(settings.serverURL)
        guard !normalized.isEmpty else {
            serverReachable = false
            serverVersion = nil
            connectionStatusText = "Enter server URL"
            return
        }
        do {
            try await client.configure(
                serverURL: normalized,
                username: settings.username,
                password: passwordInput,
                mcpToken: mcpTokenInput
            )
            let ok = try await client.checkHealth()
            serverReachable = ok
            if ok {
                serverVersion = await client.fetchServerVersion()
            } else {
                serverVersion = nil
            }
            connectionStatusText = ok ? (isAuthenticated ? "Connected" : "Online · Sign in") : "Unexpected reply"
        } catch {
            serverReachable = false
            serverVersion = nil
            connectionStatusText = hasCachedSnapshot ? "Offline (cached)" : "Unreachable"
        }
    }

    public func signInAndLoad(silent: Bool = false) async {
        let normalized = ConnectionSettings.normalize(settings.serverURL)
        guard !normalized.isEmpty else {
            lastError = "Enter your Tesserae server URL (e.g. \(ConnectionSettings.placeholderURL))."
            if !silent { showToast(lastError!, isError: true) }
            return
        }
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            try await client.configure(
                serverURL: normalized,
                username: settings.username,
                password: passwordInput,
                mcpToken: mcpTokenInput
            )
            try await client.signIn()
            settings.serverURL = normalized
            settings.recordRecentServer(normalized)
            let pwStatus = KeychainStore.save(passwordInput, serverURL: normalized, kind: .password)
            let tokenStatus: OSStatus
            if !mcpTokenInput.isEmpty {
                tokenStatus = KeychainStore.save(mcpTokenInput, serverURL: normalized, kind: .mcpToken)
            } else {
                tokenStatus = KeychainStore.delete(serverURL: normalized, kind: .mcpToken)
            }
            if pwStatus != errSecSuccess || (tokenStatus != errSecSuccess && tokenStatus != errSecItemNotFound) {
                showToast("Warning: Keychain did not save credentials (status \(pwStatus != errSecSuccess ? pwStatus : tokenStatus)).", isError: true)
            }
            isAuthenticated = true
            hasLiveSession = true
            isDemoMode = false
            serverReachable = true
            sessionRevision += 1
            connectionStatusText = "Syncing…"
            Task { [weak self] in
                guard let self else { return }
                let ver = await self.client.fetchServerVersion()
                if let ver { self.serverVersion = ver }
            }

            // Fast first-paint: unblock splash as soon as view.json returns (~0.2s),
            // then stream lineups/dashboards, batteries, and HA entities in parallel!
            await refreshViewOnly()
            isBootstrapping = false
            restartBackgroundLoops()
            Task { [weak self] in
                await self?.refreshLineupsAndDashboards(keepLocalChanges: true)
            }
            Task { [weak self] in
                await self?.refreshSecondaryTelemetry()
            }
            if !silent {
                showToast("Connected to \(normalized)")
            }
        } catch {
            // Keep cached offline view on pure transient network failure; drop to Sign In only on auth failure
            hasLiveSession = false
            if case TesseraeError.loginFailed = error {
                isAuthenticated = false
                hasCachedSnapshot = false
            } else if case TesseraeError.authRequired = error {
                isAuthenticated = false
                hasCachedSnapshot = false
            } else if !hasCachedSnapshot {
                isAuthenticated = false
            }
            connectionStatusText = isAuthenticated ? "Offline (cached)" : "Sign in failed"
            lastError = error.localizedDescription
            if !silent {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    public func clearLocalCache() {
        SnapshotCache.clear()
        imageCache.removeAll()
        try? FileManager.default.removeItem(at: Self.thumbCacheDir)
        hasCachedSnapshot = false
        showToast("Cleared local cache — refreshing live data")
        Task { await refreshAll(keepLocalChanges: true) }
    }

    public func signOut() async {
        stopBackgroundLoops()
        await client.clearCookies()
        try? await client.configure(
            serverURL: settings.serverURL.isEmpty ? ConnectionSettings.placeholderURL : settings.serverURL,
            username: settings.username,
            password: "",
            mcpToken: ""
        )
        KeychainStore.delete(serverURL: settings.serverURL, kind: .password)
        KeychainStore.delete(serverURL: settings.serverURL, kind: .mcpToken)
        SnapshotCache.clear()
        imageCache.removeAll()
        try? FileManager.default.removeItem(at: Self.thumbCacheDir)
        isAuthenticated = false
        hasLiveSession = false
        isDemoMode = false
        hasCachedSnapshot = false
        passwordInput = ""
        mcpTokenInput = ""
        serverVersion = nil
        lastSyncedAt = nil
        lastLineupsSyncAt = nil
        lastEntitiesSyncAt = nil
        lastBatteriesSyncAt = nil
        lastError = nil
        viewPayload = nil
        dashboards = []
        entityNames = [:]
        haEntities = []
        events = []
        batteryByDevice = [:]
        hardwareInfoByDevice = [:]
        firmwareRows = []
        lastFirmwareSyncAt = nil
        staging = StagingEngine()
        connectionStatusText = serverReachable ? "Online · Sign in" : "Disconnected"
    }

    public func enterDemoMode() {
        stopBackgroundLoops()
        isDemoMode = true
        isAuthenticated = true
        serverReachable = true
        connectionStatusText = "Demo Preview"
        viewPayload = DemoFixtures.sampleViewPayload()
        dashboards = DemoFixtures.sampleDashboards
        haEntities = DemoFixtures.sampleEntities
        events = DemoFixtures.sampleEvents()
        staging = StagingEngine(baseline: DemoFixtures.sampleEditableLineups())
        var bats: [String: BatterySeriesResponse] = [:]
        for id in ["panel_hallway", "panel_living", "panel_kitchen", "panel_office", "panel_studio"] {
            bats[id] = DemoFixtures.sampleBatterySeries(for: id)
        }
        batteryByDevice = bats
        lastSyncedAt = Date()
        showToast("Exploring offline demo data")
    }

    // MARK: - Section-Level Partial Refresh

    public func refreshAll(keepLocalChanges: Bool = true) async {
        if isDemoMode {
            lastSyncedAt = Date()
            return
        }
        guard hasLiveSession else {
            if !passwordInput.isEmpty && !isBusy {
                await signInAndLoad(silent: true)
            }
            return
        }
        await refreshViewOnly()
        async let lineupsTask: Void = refreshLineupsAndDashboards(keepLocalChanges: keepLocalChanges)
        async let secondaryTask: Void = refreshSecondaryTelemetry()
        _ = await (lineupsTask, secondaryTask)
    }

    public func handleAppDidBecomeActive() async {
        guard !isDemoMode, isAuthenticated else { return }
        if !hasLiveSession {
            if !isBusy && !passwordInput.isEmpty {
                await bootstrap()
            }
            return
        }
        let now = Date()
        if lastSyncedAt.map({ now.timeIntervalSince($0) > 30 }) ?? true {
            await refreshViewOnly()
        }
        if staging.baseline.isEmpty || dashboards.isEmpty || (lastLineupsSyncAt.map({ now.timeIntervalSince($0) > 120 }) ?? true) {
            await refreshLineupsAndDashboards(keepLocalChanges: true)
        }
    }

    public func refreshSection(_ section: SidebarDestination, force: Bool = false) async {
        if isDemoMode || !hasLiveSession { return }
        // Run outside the view's cancellable .task(id: selection) so browsing tabs rapidly
        // never aborts an in-flight refresh or leaves Lineups/Dashboards half-loaded.
        Task { @MainActor [weak self] in
            guard let self else { return }
            let now = Date()
            let missingEditorData = self.staging.baseline.isEmpty || self.dashboards.isEmpty
            switch section {
            case .overview:
                if force || (self.lastSyncedAt.map { now.timeIntervalSince($0) > 12 } ?? true) {
                    await self.refreshViewOnly()
                }
                if force || missingEditorData || (self.lastLineupsSyncAt.map { now.timeIntervalSince($0) > 20 } ?? true) {
                    await self.refreshLineupsAndDashboards(keepLocalChanges: true)
                }
            case .lineups, .dashboards:
                if force || missingEditorData || (self.lastLineupsSyncAt.map { now.timeIntervalSince($0) > 12 } ?? true) {
                    await self.refreshLineupsAndDashboards(keepLocalChanges: true)
                }
            case .conditions:
                if force || missingEditorData || (self.lastLineupsSyncAt.map { now.timeIntervalSince($0) > 20 } ?? true) {
                    await self.refreshLineupsAndDashboards(keepLocalChanges: true)
                }
                if force || self.haEntities.isEmpty || (self.lastEntitiesSyncAt.map { now.timeIntervalSince($0) > 30 } ?? true) {
                    await self.refreshHAEntities()
                }
            case .display(let id):
                if force || (self.lastSyncedAt.map { now.timeIntervalSince($0) > 10 } ?? true) {
                    await self.refreshViewOnly()
                }
                await self.refreshBattery(for: id, hours: self.batteryWindow.rawValue)
                if force || (self.lastFirmwareSyncAt.map { now.timeIntervalSince($0) > 300 } ?? true) {
                    await self.refreshFirmwareStatuses()
                }
            case .activity:
                await self.refreshEvents()
            case .presets:
                break
            }
        }
    }

    public func refreshViewOnly() async {
        if isDemoMode || !hasLiveSession || isRefreshingView { return }
        isRefreshingView = true
        defer { isRefreshingView = false }
        do {
            let vm = try await client.fetchLineupsView(dayOffset: selectedDayOffset)
            guard !Task.isCancelled else { return }
            self.viewPayload = vm
            self.lastSyncedAt = Date()
            self.connectionStatusText = "Connected"
            self.lastError = nil
            persistSnapshot()
        } catch is CancellationError {
            return
        } catch let urlErr as URLError where urlErr.code == .cancelled {
            return
        } catch TesseraeError.authRequired {
            hasLiveSession = false
            isAuthenticated = false
            connectionStatusText = "Session expired"
            stopBackgroundLoops()
        } catch {
            lastError = error.localizedDescription
            connectionStatusText = hasCachedSnapshot ? "Sync error (cached)" : "Sync error"
        }
    }

    public func refreshLineupsAndDashboards(keepLocalChanges: Bool = true) async {
        if isDemoMode || !hasLiveSession || isRefreshingLineups { return }
        isRefreshingLineups = true
        let initialLoad = staging.baseline.isEmpty
        if initialLoad { isLoadingLineups = true }
        defer {
            isRefreshingLineups = false
            isLoadingLineups = false
        }
        var deckIds = Set<String>()
        if let vm = viewPayload {
            for d in vm.displays {
                for l in d.lineups { deckIds.insert(l.id) }
            }
            for l in vm.unassigned { deckIds.insert(l.id) }
        } else {
            deckIds = Set(staging.baseline.keys)
        }
        do {
            let bundle = try await client.fetchAllEditorData(deckIds: Array(deckIds))
            guard !Task.isCancelled else { return }
            guard deckIds.isEmpty || !bundle.lineups.isEmpty else { return }
            if !bundle.dashboards.isEmpty || dashboards.isEmpty {
                self.dashboards = bundle.dashboards
            }
            if !bundle.entityNames.isEmpty {
                self.entityNames = bundle.entityNames
            }
            if !bundle.lineups.isEmpty || staging.baseline.isEmpty {
                self.staging.mergeServerBaseline(bundle.lineups, keepLocalChanges: keepLocalChanges)
            }
            self.lastLineupsSyncAt = Date()
            self.hasCachedSnapshot = true
            persistSnapshot()
        } catch is CancellationError {
            return
        } catch let urlErr as URLError where urlErr.code == .cancelled {
            return
        } catch TesseraeError.authRequired {
            hasLiveSession = false
            isAuthenticated = false
            connectionStatusText = "Session expired"
            stopBackgroundLoops()
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func refreshSecondaryTelemetry() async {
        if isDemoMode || !hasLiveSession { return }
        async let entitiesTask: Void = refreshHAEntities()
        async let eventsTask: Void = refreshEvents()
        async let fwTask: Void = refreshFirmwareStatuses()
        async let hwTask = try? client.fetchMCPDevices()
        async let batTask: Void = refreshBatteries(for: displays.map(\.id))
        let (_, _, _, hw, _) = await (entitiesTask, eventsTask, fwTask, hwTask, batTask)
        if let hw {
            self.hardwareInfoByDevice = Dictionary(uniqueKeysWithValues: hw.map { ($0.id, $0) })
        }
    }

    public func refreshFirmwareStatuses() async {
        if isDemoMode || !isAuthenticated { return }
        if let rows = try? await client.fetchFirmwareStatuses() {
            self.firmwareRows = rows
            self.lastFirmwareSyncAt = Date()
        }
    }

    public func refreshEvents(limit: Int = 100) async {
        if isDemoMode || !isAuthenticated || isRefreshingEvents { return }
        isRefreshingEvents = true
        defer { isRefreshingEvents = false }
        if let recent = try? await client.fetchRecentEvents(limit: limit), !recent.isEmpty {
            var byId = Dictionary(uniqueKeysWithValues: events.map { ($0.id, $0) })
            for row in recent { byId[row.id] = row }
            events = Array(byId.values.sorted { $0.timestamp > $1.timestamp }.prefix(250))
        }
    }

    public func refreshHAEntities() async {
        if isDemoMode || !isAuthenticated || isRefreshingEntities { return }
        isRefreshingEntities = true
        defer { isRefreshingEntities = false }
        if let ents = try? await client.fetchHAEntities() {
            self.haEntities = ents
            self.lastEntitiesSyncAt = Date()
        }
    }

    public func refreshBattery(for deviceId: String, hours: Int? = nil) async {
        if isDemoMode {
            let h = hours ?? batteryWindow.rawValue
            var demo = DemoFixtures.sampleBatterySeries(for: deviceId)
            demo.windowDays = max(1, h / 24)
            batteryByDevice[deviceId] = demo
            return
        }
        guard isAuthenticated else { return }
        isRefreshingBatteries = true
        defer { isRefreshingBatteries = false }
        let targetHours = hours ?? batteryWindow.rawValue
        if let series = try? await client.fetchBatterySeries(deviceId: deviceId, hours: targetHours) {
            batteryByDevice[deviceId] = series
            persistSnapshot()
        }
    }

    public func setBatteryWindow(_ window: BatteryWindow, deviceId: String) async {
        batteryWindow = window
        await refreshBattery(for: deviceId, hours: window.rawValue)
    }

    private func persistSnapshot() {
        guard !isDemoMode else { return }
        let snap = CachedWorkspaceSnapshot(
            serverURL: settings.serverURL,
            savedAt: lastSyncedAt ?? Date(),
            viewPayload: viewPayload,
            lineups: staging.baseline,
            dashboards: dashboards,
            entityNames: entityNames,
            batteryByDevice: batteryByDevice
        )
        SnapshotCache.save(snap)
    }

    private func refreshBatteries(for deviceIds: [String]) async {
        if isDemoMode || !isAuthenticated || isRefreshingBatteries { return }
        isRefreshingBatteries = true
        defer { isRefreshingBatteries = false }
        var next = batteryByDevice
        for id in deviceIds {
            if let series = try? await client.fetchBatterySeries(deviceId: id, hours: batteryWindow.rawValue) {
                next[id] = series
            }
        }
        batteryByDevice = next
        lastBatteriesSyncAt = Date()
        persistSnapshot()
    }

    public func selectDayOffset(_ offset: Int) async {
        selectedDayOffset = offset
        await refreshViewOnly()
    }

    public func restartBackgroundLoops() {
        stopBackgroundLoops()
        guard isAuthenticated, !isDemoMode else { return }
        if settings.refreshCadence.rawValue > 0 {
            let interval = settings.refreshCadence.rawValue
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(interval))
                    if Task.isCancelled { break }
                    guard let self else { break }
                    await self.refreshViewOnly()
                    let needsEditorSync = self.staging.baseline.isEmpty
                        || self.dashboards.isEmpty
                        || (self.lastLineupsSyncAt.map { Date().timeIntervalSince($0) > 120 } ?? true)
                    if needsEditorSync {
                        await self.refreshLineupsAndDashboards(keepLocalChanges: true)
                    }
                }
            }
        }
        if settings.liveEventsEnabled {
            sseTask = Task { [weak self] in
                guard let self else { return }
                while !Task.isCancelled {
                    self.sseConnected = true
                    do {
                        let stream = await self.client.streamEvents()
                        for try await ev in stream {
                            if Task.isCancelled { break }
                            self.prependEvent(ev)
                        }
                    } catch {
                        self.sseConnected = false
                        if Task.isCancelled { break }
                        try? await Task.sleep(for: .seconds(5))
                    }
                }
                self.sseConnected = false
            }
        }
    }

    public func stopBackgroundLoops() {
        pollTask?.cancel()
        pollTask = nil
        sseTask?.cancel()
        sseTask = nil
        sseConnected = false
    }

    private func prependEvent(_ ev: ServerEvent) {
        if events.first?.id == ev.id { return }
        events.insert(ev, at: 0)
        if events.count > 250 { events.removeLast(events.count - 250) }
    }

    // MARK: - Authenticated Image Cache (Memory + Disk)

    private static var thumbCacheDir: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = caches.appendingPathComponent("TesseraeDesk/thumbs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        return dir
    }

    private func thumbDiskURL(for path: String) -> URL {
        // Stable FNV-1a 64-bit hex filename (safe across launches & paths)
        var hash: UInt64 = 14695981039346656037
        for byte in path.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return Self.thumbCacheDir.appendingPathComponent(String(format: "%016llx.img", hash))
    }

    /// Strictly O(1) memory-only lookup so SwiftUI body evaluation NEVER blocks on disk I/O or image decoding.
    public func cachedImage(for path: String) -> NSImage? {
        imageCache[path]
    }

    public func loadImage(path: String) async -> NSImage? {
        if let hit = imageCache[path] { return hit }
        if path.isEmpty { return nil }
        let file = thumbDiskURL(for: path)

        // 1. Check disk cache & decode off the main thread
        let diskCG: CGImage? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: file) else { return nil }
            return Self.decodeCGImage(data)
        }.value
        if let diskCG {
            let img = NSImage(cgImage: diskCG, size: NSSize(width: diskCG.width, height: diskCG.height))
            imageCache[path] = img
            return img
        }

        if isDemoMode { return nil }

        // 2. Fetch over LAN, decode & write disk cache off the main thread
        guard let data = try? await client.fetchImageData(relativeOrAbsolutePath: path) else {
            return nil
        }
        let fetchedCG: CGImage? = await Task.detached(priority: .userInitiated) {
            let decoded = Self.decodeCGImage(data)
            if decoded != nil {
                try? data.write(to: file, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
            return decoded
        }.value
        guard let fetchedCG else { return nil }
        let img = NSImage(cgImage: fetchedCG, size: NSSize(width: fetchedCG.width, height: fetchedCG.height))
        imageCache[path] = img
        return img
    }

    private nonisolated static func decodeCGImage(_ data: Data) -> CGImage? {
        if let src = CGImageSourceCreateWithData(data as CFData, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            return cg
        }
        return nil
    }

    // MARK: - Staged Mutations (NEVER touch server until Deploy!)

    public func stageUpdate(_ lineup: EditableLineup, toastMessage: String? = nil) {
        staging.upsertDraft(lineup)
        if let msg = toastMessage { showToast(msg) }
    }

    public func stageToggleEnabled(id: String) {
        guard var copy = staging.working[id] else { return }
        copy.enabled.toggle()
        withAnimation(StudioMotion.snappy) {
            staging.upsertDraft(copy)
        }
        showToast(copy.enabled ? "Staged enable for \(copy.name)" : "Staged pause for \(copy.name)")
    }

    public func stageDuplicate(id: String) {
        guard let source = staging.working[id] else { return }
        let baseName = "\(source.name) Copy"
        let newId = uniqueLineupId(from: baseName)
        var copy = source
        copy.id = newId
        copy.name = baseName
        copy.isNew = true
        copy.revision = ""
        copy.enabled = false
        staging.upsertDraft(copy)
        editingLineup = copy
        showToast("Staged duplicate \"\(copy.name)\" (paused)")
    }

    public func stageDelete(id: String) {
        let name = staging.working[id]?.name ?? id
        staging.markDeleted(id: id)
        if editingLineup?.id == id { editingLineup = nil }
        showToast("Staged deletion of \"\(name)\"")
    }

    public func stageRestore(id: String) {
        staging.restoreDeleted(id: id)
        showToast("Restored lineup")
    }

    public func revertLineup(id: String) {
        staging.revert(id: id)
        if let orig = staging.working[id], editingLineup?.id == id {
            editingLineup = orig
        }
        showToast("Reverted local changes")
    }

    public func discardAllChanges() {
        staging.discardAll()
        editingLineup = nil
        showToast("Discarded all staged changes")
    }

    public func uniqueLineupId(from name: String) -> String {
        let base = TimelineMath.slugify(name)
        var candidate = base
        var idx = 2
        let existing = Set(staging.working.keys).union(staging.baseline.keys).union(staging.deletedIds)
        while existing.contains(candidate) {
            candidate = "\(base)_\(idx)"
            idx += 1
        }
        return candidate
    }

    // MARK: - Deploy

    public func deployAll(consentFor changeId: String? = nil, consentMode: BindConsentMode = .none) async {
        let changes = stagedChanges
        guard !changes.isEmpty else { return }

        if isDemoMode {
            isDeploying = true
            deployProgressText = "Applying \(changes.count) demo change(s)…"
            try? await Task.sleep(for: .milliseconds(450))
            for ch in changes {
                staging.markDeployed(id: ch.lineupId)
            }
            isDeploying = false
            deployProgressText = ""
            showDeploySheet = false
            showToast("Deployed \(changes.count) change(s) in demo mode")
            return
        }

        isDeploying = true
        defer {
            isDeploying = false
            deployProgressText = ""
        }

        var succeeded = 0
        var collectedWarnings: [String] = []
        for (idx, ch) in changes.enumerated() {
            deployProgressText = "Deploying \(idx + 1)/\(changes.count): \(ch.lineupName)…"
            let mode: BindConsentMode = (ch.lineupId == changeId) ? consentMode : .none
            do {
                let res = try await client.deploy(change: ch, consent: mode)
                staging.markDeployed(id: ch.lineupId)
                succeeded += 1
                collectedWarnings.append(contentsOf: res.warnings)
            } catch TesseraeError.bindConsentRequired(let msg, _, let pageIds, _) {
                pendingBindConsent = PendingBindConsent(change: ch, message: msg, pageIds: pageIds)
                showToast("Binding choice needed for \(ch.lineupName)", isError: true)
                return
            } catch {
                showToast("Failed on \(ch.lineupName): \(error.localizedDescription)", isError: true)
                return
            }
        }

        await refreshAll(keepLocalChanges: false)
        showDeploySheet = false
        if collectedWarnings.isEmpty {
            showToast("Deployed \(succeeded) change(s) to Tesserae")
        } else {
            showToast("Deployed \(succeeded) change(s) (\(collectedWarnings.count) warning(s))")
        }
    }

    // MARK: - Live Hardware Actions (immediate)

    public func pushLineupNow(id: String) async {
        if isDemoMode {
            showToast("Simulated push for \"\(staging.working[id]?.name ?? id)\"")
            return
        }
        do {
            try await client.pushDeckNow(id: id)
            showToast("Pushed lineup to panel(s)")
            await refreshViewOnly()
        } catch {
            showToast("Push failed: \(error.localizedDescription)", isError: true)
        }
    }

    public func stepLineup(id: String, direction: String) async {
        if isDemoMode {
            showToast("Simulated \(direction) step")
            return
        }
        do {
            try await client.stepDeck(id: id, direction: direction)
            showToast("Stepped \(direction)")
            await refreshViewOnly()
        } catch {
            showToast("Step failed: \(error.localizedDescription)", isError: true)
        }
    }

    public func pushStepNow(deckId: String, pageId: String, displayId: String? = nil) async {
        if isDemoMode {
            showToast("Simulated push of step to panel")
            return
        }
        do {
            try await client.pushStepNow(deckId: deckId, pageId: pageId, displayId: displayId)
            showToast("Sent dashboard to display")
            await refreshViewOnly()
        } catch {
            showToast("Push failed: \(error.localizedDescription)", isError: true)
        }
    }

    public func resumeLineup(for display: DisplayView) async {
        let sync = syncStatus(for: display)
        guard let lineupId = sync.targetLineupId else {
            showToast("No enabled lineup found for \(display.name)", isError: true)
            return
        }
        let lineupName = sync.targetLineupName ?? lineupId
        if isDemoMode {
            showToast("Resumed \"\(lineupName)\" on \(display.name) (demo)")
            return
        }
        do {
            try await client.pushDeckNow(id: lineupId)
            if sync.kind == .held {
                showToast("Resumed \"\(lineupName)\" on \(display.name) (existing hold timer runs until expiry)")
            } else {
                showToast("Resumed \"\(lineupName)\" on \(display.name)")
            }
            await refreshViewOnly()
        } catch {
            showToast("Resume failed: \(error.localizedDescription)", isError: true)
        }
    }

    public func pushDashboardNow(pageId: String, pageName: String, targetDeviceIds: [String]? = nil, hold: SendHoldOption = .none, preferredDisplayId: String? = nil) async {
        let nextAtHint: String? = {
            let candidates: [String]
            if let targetDeviceIds, !targetDeviceIds.isEmpty {
                candidates = targetDeviceIds
            } else if let preferredDisplayId {
                candidates = [preferredDisplayId]
            } else {
                candidates = dashboardMap[pageId]?.deviceIds ?? []
            }
            guard candidates.count == 1, let onlyId = candidates.first, let display = displayMap[onlyId] else {
                return nil
            }
            let at = display.nextUpdate?.atLabel.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return at.isEmpty ? nil : at
        }()

        func successToast(targetLabel: String?) -> String {
            let dest = targetLabel.map { " to \($0)" } ?? ""
            if hold == .none {
                if let nextAtHint {
                    return "Sent \"\(pageName)\"\(dest) · rotation resumes at \(nextAtHint)"
                }
                return "Sent \"\(pageName)\"\(dest) · rotation resumes on next step"
            }
            let shortHold = hold.displayName.replacingOccurrences(of: "Hold ", with: "")
            return "Sent \"\(pageName)\"\(dest) · held \(shortHold). Tap Resume anytime."
        }

        if isDemoMode {
            let targetLabel = preferredDisplayId.flatMap { displayNamesMap[$0] }
            showToast("Simulated: \(successToast(targetLabel: targetLabel))")
            return
        }
        do {
            if let targetDeviceIds, !targetDeviceIds.isEmpty, hasMCPTokenConfigured {
                let res = try await client.pushPageToDevicesViaMCP(pageId: pageId, deviceIds: targetDeviceIds)
                if !res.errors.isEmpty {
                    showToast("Push had errors: \(res.errors.joined(separator: ", "))", isError: true)
                } else {
                    let names = (res.sent.isEmpty ? targetDeviceIds : res.sent).map { displayNamesMap[$0] ?? $0 }.joined(separator: ", ")
                    showToast(successToast(targetLabel: names))
                }
            } else {
                try await client.pushPageToBoundPanels(pageId: pageId, holdMinutes: hold.minutes)
                let label: String? = {
                    if let preferredDisplayId, (dashboardMap[pageId]?.deviceIds.count ?? 0) <= 1 {
                        return displayNamesMap[preferredDisplayId]
                    }
                    let ids = dashboardMap[pageId]?.deviceIds ?? []
                    return ids.count == 1 ? displayNamesMap[ids[0]] : "bound panel(s)"
                }()
                showToast(successToast(targetLabel: label))
            }
            await refreshViewOnly()
        } catch {
            showToast("Push failed: \(error.localizedDescription)", isError: true)
        }
    }

    public func testConditionsLive(_ conditions: [LineupCondition]) async -> Result<ConditionTestResponse, Error> {
        if isDemoMode {
            let fakeData = """
            {"all_passed": true, "results": [\(conditions.map {
                "{\"passed\": true, \"observed\": \"Demo match\", \"reason\": \"\", \"source_kind\": \"\($0.sourceKind.rawValue)\", \"source_id\": \"\($0.sourceId)\", \"operator\": \"\($0.operatorName)\"}"
            }.joined(separator: ","))]}
            """.data(using: .utf8)!
            if let decoded = try? JSONDecoder().decode(ConditionTestResponse.self, from: fakeData) {
                return .success(decoded)
            }
        }
        do {
            let res = try await client.testConditions(conditions)
            return .success(res)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Presets

    public func saveCurrentAsPreset(name: String, notes: String) {
        let preset = LineupPreset(name: name, notes: notes, lineups: allLineups)
        presets.insert(preset, at: 0)
        try? PresetStore.save(presets)
        showToast("Saved preset \"\(name)\"")
    }

    public func stagePreset(_ preset: LineupPreset) {
        staging.applyPreset(preset)
        let count = staging.pendingCount
        showToast(count == 0 ? "Preset matches live lineups" : "Staged \(count) change(s) from \"\(preset.name)\" — hit Deploy")
    }

    public func deletePreset(id: UUID) {
        presets.removeAll { $0.id == id }
        try? PresetStore.save(presets)
        showToast("Deleted preset")
    }

    public func exportPresetsJSON(_ list: [LineupPreset]) throws -> Data {
        try PresetStore.exportData(list)
    }

    public func importPresets(from url: URL) {
        do {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let imported = try PresetStore.importPresets(from: data)
            guard !imported.isEmpty else {
                showToast("No presets found in file", isError: true)
                return
            }
            var existingIds = Set(presets.map(\.id))
            var added: [LineupPreset] = []
            for var preset in imported {
                if existingIds.contains(preset.id) {
                    preset.id = UUID()
                }
                existingIds.insert(preset.id)
                added.append(preset)
            }
            presets.insert(contentsOf: added, at: 0)
            try PresetStore.save(presets)
            showToast("Imported \(added.count) preset(s)")
        } catch {
            showToast("Import failed: \(error.localizedDescription)", isError: true)
        }
    }

    public var hasMCPTokenConfigured: Bool {
        !mcpTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var authModeLabel: String {
        if isDemoMode { return "Demo Mode" }
        return hasMCPTokenConfigured ? "Session Cookie + MCP" : "Session Cookie"
    }

    public func diagnosticsSummary() -> String {
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let syncStamp: String
        if let lastSyncedAt {
            let fmt = ISO8601DateFormatter()
            syncStamp = fmt.string(from: lastSyncedAt)
        } else {
            syncStamp = "never"
        }
        return [
            "Tesserae Desk: \(appVersion) (build \(build))",
            "macOS: \(osVersion)",
            "Server URL: \(settings.serverURL.isEmpty ? "(not set)" : settings.serverURL)",
            "Server Version: \(serverVersion.map { "v\($0)" } ?? "unknown")",
            "Reachable: \(serverReachable ? "yes" : "no")",
            "Auth Mode: \(authModeLabel)",
            "MCP Token: \(hasMCPTokenConfigured ? "configured" : "not set")",
            "SSE Stream: \(sseConnected ? "connected" : "idle")",
            "Snapshot Cache: \(hasCachedSnapshot ? "active" : "empty")",
            "Last Synced: \(syncStamp)",
            "Loaded: \(displays.count) displays, \(allLineups.count) lineups, \(dashboards.count) dashboards, \(haEntities.count) HA entities, \(events.count) events, \(presets.count) presets",
            "Last Error: \(lastError ?? "none")"
        ].joined(separator: "\n")
    }

    // MARK: - Toasts & Persistence

    public func showToast(_ text: String, isError: Bool = false) {
        toastTask?.cancel()
        withAnimation(StudioMotion.snappy) {
            toast = ToastMessage(text: text, isError: isError)
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 5.0 : 3.2))
            guard !Task.isCancelled else { return }
            withAnimation(StudioMotion.snappy) {
                self?.toast = nil
            }
        }
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    private static func loadSettings() -> ConnectionSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(ConnectionSettings.self, from: data) else {
            return ConnectionSettings()
        }
        return decoded
    }
}
