import Foundation

public struct CachedWorkspaceSnapshot: Codable, Sendable {
    public var serverURL: String
    public var savedAt: Date
    public var viewPayload: LineupsViewPayload?
    public var lineups: [String: EditableLineup]
    public var dashboards: [DashboardSummary]
    public var entityNames: [String: String]
    public var batteryByDevice: [String: BatterySeriesResponse]

    public init(
        serverURL: String,
        savedAt: Date = Date(),
        viewPayload: LineupsViewPayload? = nil,
        lineups: [String: EditableLineup] = [:],
        dashboards: [DashboardSummary] = [],
        entityNames: [String: String] = [:],
        batteryByDevice: [String: BatterySeriesResponse] = [:]
    ) {
        self.serverURL = ConnectionSettings.normalize(serverURL)
        self.savedAt = savedAt
        self.viewPayload = viewPayload
        self.lineups = lineups
        self.dashboards = dashboards
        self.entityNames = entityNames
        self.batteryByDevice = batteryByDevice
    }
}

/// Persists non-sensitive workspace state so launches show real data instantaneously while live sync runs per section.
public enum SnapshotCache {
    public static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("TesseraeDesk", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        return dir.appendingPathComponent("cache.json")
    }

    public static func load(forServerURL serverURL: String, from url: URL = defaultFileURL) -> CachedWorkspaceSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let snap = try? dec.decode(CachedWorkspaceSnapshot.self, from: data) else { return nil }
        let normalized = ConnectionSettings.normalize(serverURL)
        guard ConnectionSettings.normalize(snap.serverURL) == normalized else { return nil }
        return snap
    }

    public static func save(_ snapshot: CachedWorkspaceSnapshot, to url: URL = defaultFileURL) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(snapshot) else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public static func clear(at url: URL = defaultFileURL) {
        try? FileManager.default.removeItem(at: url)
    }
}
