import Foundation

public enum ChangeKind: String, Sendable, Equatable {
    case added
    case modified
    case deleted
}

public struct FieldDiff: Sendable, Equatable, Identifiable {
    public var id: String { field }
    public let field: String
    public let before: String
    public let after: String

    public init(field: String, before: String, after: String) {
        self.field = field
        self.before = before
        self.after = after
    }
}

public struct StagedChange: Sendable, Equatable, Identifiable {
    public var id: String { lineupId }
    public let lineupId: String
    public let kind: ChangeKind
    public let lineupName: String
    public let deviceIds: [String]
    public let before: EditableLineup?
    public let after: EditableLineup?
    public let diffs: [FieldDiff]
}

public enum ValidationSeverity: String, Sendable, Equatable {
    case error
    case warning
}

public struct ValidationIssue: Sendable, Equatable, Identifiable {
    public let id: String
    public let severity: ValidationSeverity
    public let lineupId: String
    public let lineupName: String
    public let title: String
    public let detail: String

    public init(
        severity: ValidationSeverity,
        lineupId: String,
        lineupName: String,
        title: String,
        detail: String
    ) {
        self.id = "\(severity.rawValue)::\(lineupId)::\(title)::\(detail)"
        self.severity = severity
        self.lineupId = lineupId
        self.lineupName = lineupName
        self.title = title
        self.detail = detail
    }
}

public struct StagingEngine: Sendable {
    public private(set) var baseline: [String: EditableLineup] = [:]
    public private(set) var working: [String: EditableLineup] = [:]
    public private(set) var deletedIds: Set<String> = []

    public init(baseline: [String: EditableLineup] = [:]) {
        self.baseline = baseline
        self.working = baseline
    }

    /// Refreshes server baseline while preserving any local uncommitted edits!
    public mutating func mergeServerBaseline(_ server: [String: EditableLineup], keepLocalChanges: Bool = true) {
        let pending = keepLocalChanges ? Set(stagedChanges.map(\.lineupId)) : []
        let localAdded = keepLocalChanges ? working.values.filter { $0.isNew } : []

        baseline = server
        if !keepLocalChanges {
            working = server
            deletedIds.removeAll()
            return
        }

        var next = server
        for id in pending {
            if deletedIds.contains(id) {
                continue
            }
            if let draft = working[id], !draft.isNew {
                var refreshed = draft
                // Adopt latest server revision only if user explicitly wants force? Keep original revision to protect against silent overwrites.
                if server[id] == nil {
                    // Deleted remotely; mark as new if user still wants it
                    refreshed.isNew = true
                    refreshed.revision = ""
                }
                next[id] = refreshed
            }
        }
        for added in localAdded {
            next[added.id] = added
        }
        deletedIds = deletedIds.intersection(Set(server.keys))
        working = next
    }

    public mutating func upsertDraft(_ lineup: EditableLineup) {
        deletedIds.remove(lineup.id)
        working[lineup.id] = lineup
    }

    public mutating func markDeleted(id: String) {
        if let existing = working[id], existing.isNew {
            working.removeValue(forKey: id)
            deletedIds.remove(id)
            return
        }
        if baseline[id] != nil {
            deletedIds.insert(id)
        }
        working.removeValue(forKey: id)
    }

    public mutating func restoreDeleted(id: String) {
        deletedIds.remove(id)
        if let orig = baseline[id] {
            working[id] = orig
        }
    }

    public mutating func revert(id: String) {
        deletedIds.remove(id)
        if let orig = baseline[id] {
            working[id] = orig
        } else {
            working.removeValue(forKey: id)
        }
    }

    public mutating func discardAll() {
        working = baseline
        deletedIds.removeAll()
    }

    public mutating func markDeployed(id: String, serverCopy: EditableLineup? = nil) {
        if deletedIds.contains(id) {
            deletedIds.remove(id)
            baseline.removeValue(forKey: id)
            working.removeValue(forKey: id)
        } else if let copy = serverCopy {
            baseline[id] = copy
            working[id] = copy
        } else if var w = working[id] {
            w.isNew = false
            baseline[id] = w
            working[id] = w
        }
    }

    /// Stages a preset snapshot across all lineups as pending changes (never mutates server directly!).
    public mutating func applyPreset(_ preset: LineupPreset) {
        let presetById = Dictionary(uniqueKeysWithValues: preset.lineups.map { ($0.id, $0) })

        // Mark baseline lineups missing from preset as deleted
        for id in baseline.keys where presetById[id] == nil {
            deletedIds.insert(id)
            working.removeValue(forKey: id)
        }

        // Remove previously staged-new items not in preset
        for (id, item) in working where item.isNew && presetById[id] == nil {
            working.removeValue(forKey: id)
        }

        // Upsert preset lineups (keeping live server revision if matching id exists!)
        for var incoming in preset.lineups {
            deletedIds.remove(incoming.id)
            if let existing = baseline[incoming.id] {
                incoming.isNew = false
                incoming.revision = existing.revision
            } else {
                incoming.isNew = true
                incoming.revision = ""
            }
            working[incoming.id] = incoming
        }
    }

    public var allActiveDrafts: [EditableLineup] {
        working.values.sorted {
            if $0.enabled != $1.enabled { return $0.enabled && !$1.enabled }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Returns lineups for a specific display either as currently deployed (`baseline`) or after pending changes (`working`).
    public func lineups(forDisplay deviceId: String, includeStaged: Bool) -> [EditableLineup] {
        let source = includeStaged ? working : baseline
        return source.values
            .filter { $0.deviceIds.contains(deviceId) }
            .sorted {
                if $0.enabled != $1.enabled { return $0.enabled && !$1.enabled }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
    }

    public func changeKind(for id: String) -> ChangeKind? {
        if deletedIds.contains(id) { return .deleted }
        guard let draft = working[id] else { return nil }
        guard let orig = baseline[id] else { return .added }
        return orig.semanticallyEquals(draft) ? nil : .modified
    }

    public var stagedChanges: [StagedChange] {
        var out: [StagedChange] = []

        for (id, draft) in working {
            if let orig = baseline[id] {
                if !orig.semanticallyEquals(draft) {
                    out.append(
                        StagedChange(
                            lineupId: id,
                            kind: .modified,
                            lineupName: draft.name,
                            deviceIds: draft.deviceIds,
                            before: orig,
                            after: draft,
                            diffs: Self.computeDiffs(before: orig, after: draft)
                        )
                    )
                }
            } else {
                out.append(
                    StagedChange(
                        lineupId: id,
                        kind: .added,
                        lineupName: draft.name,
                        deviceIds: draft.deviceIds,
                        before: nil,
                        after: draft,
                        diffs: [
                            FieldDiff(field: "New Lineup", before: "—", after: "\(draft.kindDisplayName) · \(draft.steps.count) dashboard(s)")
                        ]
                    )
                )
            }
        }

        for id in deletedIds {
            if let orig = baseline[id] {
                out.append(
                    StagedChange(
                        lineupId: id,
                        kind: .deleted,
                        lineupName: orig.name,
                        deviceIds: orig.deviceIds,
                        before: orig,
                        after: nil,
                        diffs: [
                            FieldDiff(field: "Status", before: orig.enabled ? "Enabled" : "Paused", after: "Will be deleted")
                        ]
                    )
                )
            }
        }

        return out.sorted {
            if $0.kind != $1.kind {
                let order: [ChangeKind: Int] = [.added: 0, .modified: 1, .deleted: 2]
                return (order[$0.kind] ?? 3) < (order[$1.kind] ?? 3)
            }
            return $0.lineupName.localizedCaseInsensitiveCompare($1.lineupName) == .orderedAscending
        }
    }

    public var hasPendingChanges: Bool { !stagedChanges.isEmpty }
    public var pendingCount: Int { stagedChanges.count }

    public static func computeDiffs(before: EditableLineup, after: EditableLineup) -> [FieldDiff] {
        var diffs: [FieldDiff] = []
        func add(_ field: String, _ b: String, _ a: String) {
            if b != a { diffs.append(FieldDiff(field: field, before: b, after: a)) }
        }
        add("Name", before.name, after.name)
        add("Enabled", before.enabled ? "On" : "Paused", after.enabled ? "On" : "Paused")
        add("Displays", before.deviceIds.joined(separator: ", "), after.deviceIds.joined(separator: ", "))
        add("Trigger", before.whenMode.displayName, after.whenMode.displayName)
        add("Window", "\(before.startTime)–\(before.endTime.isEmpty ? "—" : before.endTime)", "\(after.startTime)–\(after.endTime.isEmpty ? "—" : after.endTime)")
        add("Days", TimelineMath.formatDays(before.daysOfWeek), TimelineMath.formatDays(after.daysOfWeek))
        add("Interval", "\(before.intervalMinutes)m", "\(after.intervalMinutes)m")
        add("Advance", before.advance, after.advance)
        add("Mode", before.advanceMode.displayName, after.advanceMode.displayName)
        add("Priority", "\(before.priority)", "\(after.priority)")
        add("Min Hold", "\(before.minHoldMinutes)m", "\(after.minHoldMinutes)m")
        add("Smart Sync", before.smartSync ? "On (\(before.smartSyncLeadS)s)" : "Off", after.smartSync ? "On (\(after.smartSyncLeadS)s)" : "Off")
        add("Ready Cache", before.readyCadence, after.readyCadence)
        add("Home Timeout", "\(before.homeTimeoutMinutes)m", "\(after.homeTimeoutMinutes)m")
        add("Fallback Page", before.fallbackPageId.isEmpty ? "None" : before.fallbackPageId, after.fallbackPageId.isEmpty ? "None" : after.fallbackPageId)

        let beforeSteps = before.steps.map { "\($0.pageId) (\($0.dwellMinutes.map { "\($0)m" } ?? "auto"))" }.joined(separator: " → ")
        let afterSteps = after.steps.map { "\($0.pageId) (\($0.dwellMinutes.map { "\($0)m" } ?? "auto"))" }.joined(separator: " → ")
        add("Steps", beforeSteps, afterSteps)

        let bConds = before.totalConditionCount
        let aConds = after.totalConditionCount
        if bConds != aConds || !zip(before.steps, after.steps).allSatisfy({
            $0.conditions.count == $1.conditions.count && zip($0.conditions, $1.conditions).allSatisfy { $0.semanticallyEquals($1) }
        }) {
            diffs.append(FieldDiff(field: "Conditions", before: "\(bConds) rule(s)", after: "\(aConds) rule(s)"))
        }
        return diffs
    }
}

// MARK: - Conflict & Validation Engine

public enum ScheduleConflictChecker {
    public static func validate(
        lineups: [EditableLineup],
        dashboards: [String: DashboardSummary] = [:],
        displayNames: [String: String] = [:],
        displayPauses: [String: PauseInfo] = [:]
    ) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []

        for lineup in lineups {
            if lineup.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                issues.append(ValidationIssue(
                    severity: .error,
                    lineupId: lineup.id,
                    lineupName: lineup.id,
                    title: "Missing name",
                    detail: "Every lineup needs a non-empty name."
                ))
            }
            if lineup.steps.isEmpty {
                issues.append(ValidationIssue(
                    severity: .error,
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    title: "No dashboards",
                    detail: "Add at least one dashboard before deploying."
                ))
            }
            if lineup.deviceIds.isEmpty && lineup.enabled {
                issues.append(ValidationIssue(
                    severity: .warning,
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    title: "Unassigned display",
                    detail: "This enabled lineup is not bound to any display."
                ))
            }
            if lineup.whenMode != .manual && lineup.daysOfWeek.isEmpty {
                issues.append(ValidationIssue(
                    severity: .error,
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    title: "No active days",
                    detail: "Pick at least one weekday for a scheduled lineup."
                ))
            }
            if lineup.whenMode == .at {
                if TimelineMath.parseHHMM(lineup.startTime, allow24: false) == nil {
                    issues.append(ValidationIssue(
                        severity: .error,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Invalid push time",
                        detail: "Use 24-hour HH:MM before 24:00 (got \"\(lineup.startTime)\")."
                    ))
                }
            } else if lineup.whenMode == .between {
                let start = TimelineMath.parseHHMM(lineup.startTime, allow24: false)
                let end = TimelineMath.parseHHMM(lineup.endTime.isEmpty ? "24:00" : lineup.endTime, allow24: true)
                if start == nil {
                    issues.append(ValidationIssue(
                        severity: .error,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Invalid start time",
                        detail: "Use 24-hour HH:MM (got \"\(lineup.startTime)\")."
                    ))
                } else if end == nil {
                    issues.append(ValidationIssue(
                        severity: .error,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Invalid end time",
                        detail: "Use 24-hour HH:MM or 24:00 (got \"\(lineup.endTime)\")."
                    ))
                } else if start == end {
                    issues.append(ValidationIssue(
                        severity: .error,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Zero-length window",
                        detail: "Start and end times must differ."
                    ))
                }
                if lineup.steps.count > 1 && lineup.totalCycleMinutes > 10_080 {
                    issues.append(ValidationIssue(
                        severity: .error,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Cycle exceeds 7 days",
                        detail: "Total dwell (\(lineup.totalCycleMinutes)m) exceeds Tesserae's 10,080m limit."
                    ))
                }
            }

            // Priority mode unreachable steps check
            if lineup.advanceMode == .priority && lineup.steps.count > 1 {
                if let firstUnconditional = lineup.steps.firstIndex(where: { $0.conditions.isEmpty }),
                   firstUnconditional < lineup.steps.count - 1 {
                    let blockedName = dashboards[lineup.steps[firstUnconditional + 1].pageId]?.name ?? lineup.steps[firstUnconditional + 1].pageId
                    issues.append(ValidationIssue(
                        severity: .warning,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Unreachable step in Priority mode",
                        detail: "Step \(firstUnconditional + 1) has no conditions so it always wins, hiding \"\(blockedName)\" and later steps."
                    ))
                }
            }

            // Condition validity & missing dashboards
            for (idx, step) in lineup.steps.enumerated() {
                if let dash = dashboards[step.pageId], dash.missing {
                    issues.append(ValidationIssue(
                        severity: .warning,
                        lineupId: lineup.id,
                        lineupName: lineup.name,
                        title: "Deleted dashboard in step \(idx + 1)",
                        detail: "\"\(dash.name)\" no longer exists on the server."
                    ))
                }
                for cond in step.conditions {
                    if cond.sourceKind == .haEntity && cond.sourceId.trimmingCharacters(in: .whitespaces).isEmpty {
                        issues.append(ValidationIssue(
                            severity: .error,
                            lineupId: lineup.id,
                            lineupName: lineup.name,
                            title: "Empty Home Assistant entity",
                            detail: "Step \(idx + 1) has an HA condition with no entity_id."
                        ))
                    } else if cond.sourceKind == .haEntity && cond.operatorName == "present_within_seconds" && cond.numberValue <= 0 {
                        issues.append(ValidationIssue(
                            severity: .error,
                            lineupId: lineup.id,
                            lineupName: lineup.name,
                            title: "Invalid freshness window",
                            detail: "Step \(idx + 1) requires seconds > 0."
                        ))
                    } else if cond.sourceKind == .timeWindow {
                        if TimelineMath.parseHHMM(cond.startLocal, allow24: false) == nil ||
                            TimelineMath.parseHHMM(cond.endLocal, allow24: false) == nil {
                            issues.append(ValidationIssue(
                                severity: .error,
                                lineupId: lineup.id,
                                lineupName: lineup.name,
                                title: "Invalid condition time window",
                                detail: "Step \(idx + 1) time window must use HH:MM (00:00–23:59)."
                            ))
                        }
                    }
                }
            }
        }

        // Device quiet-hours overlaps
        for lineup in lineups where lineup.enabled && lineup.whenMode != .manual {
            for deviceId in lineup.deviceIds {
                guard let pause = displayPauses[deviceId],
                      let overlap = TimelineMath.quietHoursOverlapSummary(
                        start: lineup.startTime,
                        end: lineup.endTime,
                        mode: lineup.whenMode,
                        days: lineup.daysOfWeek,
                        pause: pause
                      ) else { continue }
                let displayName = displayNames[deviceId] ?? deviceId
                let pauseLabel = pause.label.isEmpty ? "\(TimelineMath.formatHHMM(pause.startMin))–\(TimelineMath.formatHHMM(pause.endMin, asEnd: true))" : pause.label
                issues.append(ValidationIssue(
                    severity: .warning,
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    title: "Overlaps quiet hours on \(displayName)",
                    detail: "Active during \(overlap), inside \(displayName)'s quiet hours (\(pauseLabel)). Pushes will be held then."
                ))
            }
        }

        // Cross-lineup time overlaps on shared displays
        let active = lineups.filter { $0.enabled && $0.whenMode == .between }
        for i in 0..<active.count {
            for j in (i + 1)..<active.count {
                let a = active[i]
                let b = active[j]
                let sharedDisplays = Set(a.deviceIds).intersection(b.deviceIds)
                guard !sharedDisplays.isEmpty else { continue }
                let overlappingDays = (0...6).filter { TimelineMath.overlaps(lhs: a, rhs: b, day: $0) }
                guard !overlappingDays.isEmpty else { continue }
                let displayLabel = sharedDisplays.map { displayNames[$0] ?? $0 }.sorted().joined(separator: ", ")
                let samePrio = a.priority == b.priority
                issues.append(ValidationIssue(
                    severity: samePrio ? .error : .warning,
                    lineupId: a.id,
                    lineupName: a.name,
                    title: samePrio ? "Schedule clash on \(displayLabel)" : "Priority overlap on \(displayLabel)",
                    detail: samePrio
                        ? "Overlaps \"\(b.name)\" on \(TimelineMath.formatDays(overlappingDays)) with equal priority (\(a.priority)). Tesserae may refuse overlapping windows."
                        : "Overlaps \"\(b.name)\" on \(TimelineMath.formatDays(overlappingDays)) (priorities \(a.priority) vs \(b.priority))."
                ))
            }
        }

        return issues
    }
}

// MARK: - Local Preset Persistence

public enum PresetStore {
    public static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("TesseraeDesk", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        return dir.appendingPathComponent("presets.json")
    }

    public static func load(from url: URL = defaultFileURL) -> [LineupPreset] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([LineupPreset].self, from: data)) ?? []
    }

    public static func save(_ presets: [LineupPreset], to url: URL = defaultFileURL) throws {
        let data = try exportData(presets)
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public static func exportData(_ presets: [LineupPreset]) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(presets)
    }

    public static func importPresets(from data: Data) throws -> [LineupPreset] {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let list = try? dec.decode([LineupPreset].self, from: data) {
            return list
        }
        if let single = try? dec.decode(LineupPreset.self, from: data) {
            return [single]
        }
        throw TesseraeError.decodingError("Expected a Tesserae preset JSON object or array of presets.")
    }
}
