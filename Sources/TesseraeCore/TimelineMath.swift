import Foundation

public struct MinuteRange: Sendable, Equatable {
    public let start: Int // 0..<1440
    public let end: Int   // 1...1440

    public init(start: Int, end: Int) {
        self.start = max(0, min(1439, start))
        self.end = max(self.start + 1, min(1440, end))
    }

    public var duration: Int { end - start }

    public func overlaps(_ other: MinuteRange) -> Bool {
        start < other.end && other.start < end
    }
}

public struct ScheduleSlice: Sendable, Equatable, Identifiable {
    public var id: String { "\(lineupId)-\(startMin)-\(endMin)-\(stepIndex)" }
    public let lineupId: String
    public let lineupName: String
    public let kind: String
    public let stepIndex: Int
    public let pageId: String
    public let startMin: Int
    public let endMin: Int
    public let dwellMinutes: Int
    public let isCurrent: Bool
}

public struct PreemptionWindow: Sendable, Equatable, Identifiable {
    public var id: String { "\(startMin)-\(endMin)-\(winnerPriority)-\(isConflict)" }
    public let startMin: Int
    public let endMin: Int
    public let winnerName: String
    public let winnerPriority: Int
    public let isConflict: Bool
}

public struct ScheduleLane: Sendable, Equatable, Identifiable {
    public var id: String { lineup.id }
    public let lineup: EditableLineup
    public let slices: [ScheduleSlice]
    public let preemptions: [PreemptionWindow]
    public let hasConflict: Bool
}

public enum TimelineMath {
    public static let dayMinutes = 1440
    public static let weekdayAbbr = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    public static let weekdaySingle = ["M", "T", "W", "T", "F", "S", "S"]

    /// Parse "HH:MM" (allowing "24:00" when allow24 is true) to minutes since midnight.
    public static func parseHHMM(_ raw: String, allow24: Bool = true) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = s.split(separator: ":")
        guard parts.count == 2,
              parts[0].count <= 2,
              parts[1].count == 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]),
              (0...59).contains(m) else {
            return nil
        }
        if h == 24 && m == 0 {
            return allow24 ? dayMinutes : nil
        }
        guard (0...23).contains(h) else { return nil }
        return h * 60 + m
    }

    public static func formatHHMM(_ minutes: Int, asEnd: Bool = false) -> String {
        if asEnd && minutes == dayMinutes { return "24:00" }
        let clamped = ((minutes % dayMinutes) + dayMinutes) % dayMinutes
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    public static func formatDuration(_ minutes: Int) -> String {
        guard minutes > 0 else { return "0m" }
        if minutes < 60 { return "\(minutes)m" }
        let h = minutes / 60
        let m = minutes % 60
        if h >= 24 && m == 0 && h % 24 == 0 {
            return "\(h / 24)d"
        }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    public static func formatDays(_ days: [Int]) -> String {
        let sorted = Array(Set(days)).filter { (0...6).contains($0) }.sorted()
        if sorted.isEmpty { return "No days" }
        if sorted == [0, 1, 2, 3, 4, 5, 6] { return "Every day" }
        if sorted == [0, 1, 2, 3, 4] { return "Weekdays" }
        if sorted == [5, 6] { return "Weekends" }
        return sorted.map { weekdayAbbr[$0] }.joined(separator: ", ")
    }

    /// Converts a lineup's start/end into 1 or 2 non-wrapping MinuteRanges inside [0, 1440].
    public static func activeRanges(start: String, end: String) -> [MinuteRange] {
        guard let s = parseHHMM(start, allow24: false) else { return [] }
        let effectiveEndRaw = end.trimmingCharacters(in: .whitespaces).isEmpty ? "24:00" : end
        guard let e = parseHHMM(effectiveEndRaw, allow24: true) else { return [] }
        if s == e { return [] }
        if e > s {
            return [MinuteRange(start: s, end: e)]
        } else {
            // Midnight wrap, e.g. 22:00 -> 06:00
            var out: [MinuteRange] = [MinuteRange(start: s, end: dayMinutes)]
            if e > 0 { out.append(MinuteRange(start: 0, end: e)) }
            return out
        }
    }

    /// Returns whether two editable lineups overlap on any day of week.
    public static func overlaps(lhs: EditableLineup, rhs: EditableLineup, day: Int) -> Bool {
        guard lhs.enabled, rhs.enabled else { return false }
        guard lhs.whenMode == .between, rhs.whenMode == .between else { return false }
        guard lhs.daysOfWeek.contains(day), rhs.daysOfWeek.contains(day) else { return false }
        let r1 = activeRanges(start: lhs.startTime, end: lhs.endTime)
        let r2 = activeRanges(start: rhs.startTime, end: rhs.endTime)
        return r1.contains { a in r2.contains { b in a.overlaps(b) } }
    }

    // MARK: - Quiet Hours & Window Summary

    /// Converts a display's PauseInfo into non-wrapping minute ranges on the given weekday (0=Mon..6=Sun).
    public static func quietHoursRanges(for pause: PauseInfo, on day: Int) -> [MinuteRange] {
        guard (0...6).contains(day) else { return [] }
        if pause.allDay.count == 7 && pause.allDay[day] {
            return [MinuteRange(start: 0, end: dayMinutes)]
        }
        let appliesToday = pause.days.isEmpty || (pause.days.count == 7 && pause.days[day])
        guard appliesToday, pause.startMin != pause.endMin else { return [] }
        let startStr = formatHHMM(pause.startMin)
        let endStr = pause.endMin == dayMinutes ? "24:00" : formatHHMM(pause.endMin)
        return activeRanges(start: startStr, end: endStr)
    }

    /// Converts a display's PauseInfo into TimelineBarView PauseSegments for a given weekday.
    public static func quietHoursSegments(for pause: PauseInfo?, on day: Int) -> [PauseSegment] {
        guard let pause else { return [] }
        return quietHoursRanges(for: pause, on: day).map { r in
            PauseSegment(
                startMin: Double(r.start),
                endMin: Double(r.end),
                leftPct: Double(r.start) / Double(dayMinutes) * 100.0,
                widthPct: Double(r.duration) / Double(dayMinutes) * 100.0,
                title: pause.label.isEmpty ? "\(formatHHMM(r.start))–\(formatHHMM(r.end, asEnd: true))" : pause.label
            )
        }
    }

    /// Merges adjacent/overlapping minute ranges in sorted order.
    public static func mergeRanges(_ ranges: [MinuteRange]) -> [MinuteRange] {
        let sorted = ranges.sorted { $0.start < $1.start }
        var out: [MinuteRange] = []
        for r in sorted {
            if let last = out.last, r.start <= last.end {
                out[out.count - 1] = MinuteRange(start: last.start, end: max(last.end, r.end))
            } else {
                out.append(r)
            }
        }
        return out
    }

    /// Computes overlapping ranges between a lineup schedule and a display's quiet hours.
    /// Returns a human-friendly description (e.g. `"05:00–06:30"` or `"at 02:00"`) if overlapping, else nil.
    public static func quietHoursOverlapSummary(
        start: String,
        end: String,
        mode: WhenMode,
        days: [Int],
        pause: PauseInfo?
    ) -> String? {
        guard let pause, mode != .manual else { return nil }
        let activeDays = days.isEmpty ? Array(0...6) : days

        switch mode {
        case .manual:
            return nil
        case .at:
            guard let t = parseHHMM(start, allow24: false) else { return nil }
            let hits = activeDays.filter { day in
                quietHoursRanges(for: pause, on: day).contains { t >= $0.start && t < $0.end }
            }
            guard !hits.isEmpty else { return nil }
            return hits.count == activeDays.count ? "at \(start)" : "at \(start) (\(formatDays(hits)))"
        case .between:
            let windowRanges = activeRanges(start: start, end: end)
            guard !windowRanges.isEmpty else { return nil }
            var overlaps: [MinuteRange] = []
            for day in activeDays {
                let pRanges = quietHoursRanges(for: pause, on: day)
                for wr in windowRanges {
                    for pr in pRanges {
                        let lo = max(wr.start, pr.start)
                        let hi = min(wr.end, pr.end)
                        if lo < hi {
                            overlaps.append(MinuteRange(start: lo, end: hi))
                        }
                    }
                }
            }
            let merged = mergeRanges(overlaps)
            guard !merged.isEmpty else { return nil }
            // Display wrapped edge nicely if both [00:00..X] and [Y..24:00] are present
            if merged.count >= 2,
               let head = merged.first, head.start == 0,
               let tail = merged.last, tail.end == dayMinutes {
                let middle = merged.dropFirst().dropLast().map { "\(formatHHMM($0.start))–\(formatHHMM($0.end, asEnd: true))" }
                let wrapped = "\(formatHHMM(tail.start))–\(formatHHMM(head.end))"
                return ([wrapped] + middle).joined(separator: ", ")
            }
            return merged.map { "\(formatHHMM($0.start))–\(formatHHMM($0.end, asEnd: true))" }.joined(separator: ", ")
        }
    }

    /// Human-readable description of a Between window, calling out midnight wraps and sleep gap clearly.
    public static func activeWindowSummary(start: String, end: String) -> String? {
        guard let s = parseHHMM(start, allow24: false) else { return nil }
        let endRaw = end.trimmingCharacters(in: .whitespaces).isEmpty ? "24:00" : end
        guard let e = parseHHMM(endRaw, allow24: true) else { return nil }
        if s == e { return "Start and end must differ." }
        if e > s {
            let dur = e - s
            return "Runs \(formatDuration(dur)) daily (\(formatHHMM(s))–\(formatHHMM(e, asEnd: true)))"
        } else {
            let activeDur = (dayMinutes - s) + e
            let sleepDur = s - e
            return "Wraps past midnight · \(formatDuration(activeDur)) active · sleeps \(formatHHMM(e))–\(formatHHMM(s)) (\(formatDuration(sleepDur)))"
        }
    }

    /// Estimates how many pushes per active day a lineup performs.
    public static func estimatedRefreshesPerDay(for lineup: EditableLineup) -> Int {
        guard lineup.enabled else { return 0 }
        switch lineup.whenMode {
        case .manual:
            return 0
        case .at:
            return 1
        case .between:
            let totalMins = activeRanges(start: lineup.startTime, end: lineup.endTime).reduce(0) { $0 + $1.duration }
            guard totalMins > 0 else { return 0 }
            if lineup.steps.count > 1 {
                let cycle = max(1, lineup.totalCycleMinutes)
                let avgStep = max(1.0, Double(cycle) / Double(lineup.steps.count))
                return max(1, Int((Double(totalMins) / avgStep).rounded(.down)))
            } else {
                let interval = max(1, lineup.intervalMinutes)
                return max(1, Int((Double(totalMins) / Double(interval)).rounded(.down)))
            }
        }
    }

    /// Builds projected timeline segments for a staged lineup on a specific day (0=Mon..6=Sun).
    public static func projectedSegments(
        for lineup: EditableLineup,
        day: Int,
        colorIndex: Int,
        nowMinute: Int? = nil,
        isToday: Bool = false
    ) -> [TimelineSegment] {
        guard lineup.enabled, lineup.daysOfWeek.contains(day) else { return [] }
        switch lineup.whenMode {
        case .manual:
            return []
        case .at:
            guard let t = parseHHMM(lineup.startTime, allow24: false) else { return [] }
            let end = min(dayMinutes, t + 12)
            return [
                TimelineSegment(
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    kind: "daily",
                    startMin: Double(t),
                    endMin: Double(end),
                    leftPct: Double(t) / Double(dayMinutes) * 100.0,
                    widthPct: Double(end - t) / Double(dayMinutes) * 100.0,
                    colorIndex: colorIndex,
                    live: false,
                    label: lineup.name,
                    title: "\(lineup.name) · Push at \(lineup.startTime)"
                )
            ]
        case .between:
            return activeRanges(start: lineup.startTime, end: lineup.endTime).map { r in
                let live = isToday && (nowMinute.map { $0 >= r.start && $0 < r.end } ?? false)
                return TimelineSegment(
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    kind: lineup.resolvedKind,
                    startMin: Double(r.start),
                    endMin: Double(r.end),
                    leftPct: Double(r.start) / Double(dayMinutes) * 100.0,
                    widthPct: Double(r.duration) / Double(dayMinutes) * 100.0,
                    colorIndex: colorIndex,
                    live: live,
                    label: lineup.name,
                    title: "\(lineup.name) · \(formatHHMM(r.start))–\(formatHHMM(r.end, asEnd: true))"
                )
            }
        }
    }

    /// Builds alternating cadence slices for the A+C Fleet Schedule row (capped smoothly for 120Hz rendering).
    public static func cadenceSlices(
        for lineup: EditableLineup,
        day: Int,
        nowMinute: Int? = nil,
        isToday: Bool = false
    ) -> [ScheduleSlice] {
        guard lineup.enabled, lineup.daysOfWeek.contains(day), !lineup.steps.isEmpty else { return [] }
        switch lineup.whenMode {
        case .manual:
            return []
        case .at:
            guard let t = parseHHMM(lineup.startTime, allow24: false) else { return [] }
            let end = min(dayMinutes, t + 16)
            return [
                ScheduleSlice(
                    lineupId: lineup.id,
                    lineupName: lineup.name,
                    kind: "daily",
                    stepIndex: 0,
                    pageId: lineup.steps[0].pageId,
                    startMin: t,
                    endMin: end,
                    dwellMinutes: 0,
                    isCurrent: false
                )
            ]
        case .between:
            guard let anchor = parseHHMM(lineup.startTime, allow24: false) else { return [] }
            let ranges = activeRanges(start: lineup.startTime, end: lineup.endTime)
            guard !ranges.isEmpty else { return [] }
            let stepDwells = lineup.steps.map { max(1, $0.effectiveDwell(defaultInterval: lineup.intervalMinutes)) }
            let cycle = max(1, stepDwells.reduce(0, +))

            // Use exact step widths when count stays compact (so 2×15m alternates cleanly!); coalesce only when very dense.
            let minBucket = max(15, lineup.steps.count == 1 ? max(30, lineup.intervalMinutes) : 15)
            var out: [ScheduleSlice] = []

            func stepAt(offsetFromAnchor: Int) -> (index: Int, pageId: String, dwell: Int) {
                let pos = ((offsetFromAnchor % cycle) + cycle) % cycle
                var acc = 0
                for (idx, d) in stepDwells.enumerated() {
                    acc += d
                    if pos < acc {
                        return (idx, lineup.steps[idx].pageId, d)
                    }
                }
                let last = lineup.steps.count - 1
                return (last, lineup.steps[last].pageId, stepDwells[last])
            }

            for range in ranges {
                let totalDur = range.duration
                // Show exact step widths up to 96 slices/day (covers every 15-minute rotation across 24h!).
                let estExact = stepDwells.isEmpty ? 1 : max(1, totalDur * lineup.steps.count / cycle)
                if estExact <= 96 && lineup.steps.count > 1 {
                    var cursor = range.start
                    while cursor < range.end {
                        let offset = cursor >= anchor ? cursor - anchor : (dayMinutes - anchor) + cursor
                        let pos = ((offset % cycle) + cycle) % cycle
                        var acc = 0
                        var hitIdx = 0
                        var remain = minBucket
                        for (idx, d) in stepDwells.enumerated() {
                            if pos < acc + d {
                                hitIdx = idx
                                remain = max(1, (acc + d) - pos)
                                break
                            }
                            acc += d
                        }
                        let end = min(range.end, cursor + remain)
                        let current = isToday && (nowMinute.map { $0 >= cursor && $0 < end } ?? false)
                        out.append(ScheduleSlice(
                            lineupId: lineup.id,
                            lineupName: lineup.name,
                            kind: lineup.resolvedKind,
                            stepIndex: hitIdx,
                            pageId: lineup.steps[hitIdx].pageId,
                            startMin: cursor,
                            endMin: end,
                            dwellMinutes: stepDwells[hitIdx],
                            isCurrent: current
                        ))
                        cursor = end
                    }
                } else {
                    let bucket = max(minBucket, Int(ceil(Double(totalDur) / 48.0 / 15.0)) * 15)
                    var cursor = range.start
                    while cursor < range.end {
                        let end = min(range.end, cursor + bucket)
                        let offset = cursor >= anchor ? cursor - anchor : (dayMinutes - anchor) + cursor
                        let step = stepAt(offsetFromAnchor: offset)
                        let current = isToday && (nowMinute.map { $0 >= cursor && $0 < end } ?? false)
                        out.append(ScheduleSlice(
                            lineupId: lineup.id,
                            lineupName: lineup.name,
                            kind: lineup.resolvedKind,
                            stepIndex: step.index,
                            pageId: step.pageId,
                            startMin: cursor,
                            endMin: end,
                            dwellMinutes: step.dwell,
                            isCurrent: current
                        ))
                        cursor = end
                    }
                }
            }
            return out
        }
    }

    /// Returns the index of the step currently active at `minute` for a lineup, or nil if outside window.
    public static func currentStepIndex(for lineup: EditableLineup, day: Int, minute: Int) -> Int? {
        guard lineup.enabled, lineup.daysOfWeek.contains(day), !lineup.steps.isEmpty else { return nil }
        guard lineup.whenMode == .between,
              let anchor = parseHHMM(lineup.startTime, allow24: false) else {
            return lineup.whenMode == .manual ? 0 : nil
        }
        let ranges = activeRanges(start: lineup.startTime, end: lineup.endTime)
        guard ranges.contains(where: { minute >= $0.start && minute < $0.end }) else { return nil }
        let stepDwells = lineup.steps.map { max(1, $0.effectiveDwell(defaultInterval: lineup.intervalMinutes)) }
        let cycle = max(1, stepDwells.reduce(0, +))
        let offset = minute >= anchor ? minute - anchor : (dayMinutes - anchor) + minute
        let pos = ((offset % cycle) + cycle) % cycle
        var acc = 0
        for (idx, d) in stepDwells.enumerated() {
            acc += d
            if pos < acc { return idx }
        }
        return lineup.steps.count - 1
    }

    /// Builds priority-ordered lanes for a display on a given weekday, computing which time spans
    /// yield to a strictly higher-priority lineup or collide with an equal-priority lineup.
    public static func buildScheduleLanes(
        for lineups: [EditableLineup],
        day: Int,
        nowMinute: Int? = nil,
        isToday: Bool = false
    ) -> [ScheduleLane] {
        let scheduled = lineups
            .filter { $0.enabled && $0.whenMode != .manual && $0.daysOfWeek.contains(day) && !$0.steps.isEmpty }
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }

        let rangesByLineup: [[MinuteRange]] = scheduled.map { l in
            switch l.whenMode {
            case .between:
                return activeRanges(start: l.startTime, end: l.endTime)
            case .at:
                guard let t = parseHHMM(l.startTime, allow24: false) else { return [] }
                return [MinuteRange(start: t, end: min(dayMinutes, t + 16))]
            case .manual:
                return []
            }
        }

        return scheduled.enumerated().map { idx, lineup in
            let myRanges = rangesByLineup[idx]
            var rawPreemptions: [PreemptionWindow] = []
            var hasConflict = false

            if lineup.whenMode == .between {
                // Compare against every other scheduled `.between` lineup
                for otherIdx in scheduled.indices where otherIdx != idx {
                    let other = scheduled[otherIdx]
                    guard other.whenMode == .between else { continue }
                    let otherRanges = rangesByLineup[otherIdx]
                    for mr in myRanges {
                        for or in otherRanges {
                            let lo = max(mr.start, or.start)
                            let hi = min(mr.end, or.end)
                            guard lo < hi else { continue }
                            if other.priority > lineup.priority {
                                rawPreemptions.append(PreemptionWindow(
                                    startMin: lo,
                                    endMin: hi,
                                    winnerName: other.name,
                                    winnerPriority: other.priority,
                                    isConflict: false
                                ))
                            } else if other.priority == lineup.priority {
                                hasConflict = true
                                rawPreemptions.append(PreemptionWindow(
                                    startMin: lo,
                                    endMin: hi,
                                    winnerName: other.name,
                                    winnerPriority: other.priority,
                                    isConflict: true
                                ))
                            }
                        }
                    }
                }
            }

            // Merge adjacent/overlapping preemption spans cleanly (higher priority wins label)
            let mergedPreemptions = mergePreemptions(rawPreemptions)
            let slices = cadenceSlices(for: lineup, day: day, nowMinute: nowMinute, isToday: isToday)
            return ScheduleLane(
                lineup: lineup,
                slices: slices,
                preemptions: mergedPreemptions,
                hasConflict: hasConflict
            )
        }
    }

    private static func mergePreemptions(_ raw: [PreemptionWindow]) -> [PreemptionWindow] {
        guard !raw.isEmpty else { return [] }
        let sorted = raw.sorted {
            if $0.startMin != $1.startMin { return $0.startMin < $1.startMin }
            if $0.isConflict != $1.isConflict { return !$0.isConflict }
            return $0.winnerPriority > $1.winnerPriority
        }
        var out: [PreemptionWindow] = []
        for p in sorted {
            if let last = out.last,
               p.startMin <= last.endMin,
               p.isConflict == last.isConflict,
               p.winnerPriority == last.winnerPriority {
                out[out.count - 1] = PreemptionWindow(
                    startMin: last.startMin,
                    endMin: max(last.endMin, p.endMin),
                    winnerName: last.winnerName,
                    winnerPriority: last.winnerPriority,
                    isConflict: last.isConflict
                )
            } else {
                out.append(p)
            }
        }
        return out
    }

    public static func slugify(_ raw: String) -> String {
        let lower = raw.lowercased()
        let allowed = lower.unicodeScalars.map { scalar -> Character in
            if CharacterSet.lowercaseLetters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                return Character(scalar)
            }
            return "_"
        }
        let collapsed = String(allowed)
            .split(separator: "_", omittingEmptySubsequences: true)
            .joined(separator: "_")
        if collapsed.isEmpty { return "lineup_\(Int.random(in: 1000...9999))" }
        return String(collapsed.prefix(48))
    }

    public static func calendar(timeZoneIdentifier: String?) -> Calendar {
        var cal = Calendar.current
        if let tzId = timeZoneIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !tzId.isEmpty,
           let tz = TimeZone(identifier: tzId) {
            cal.timeZone = tz
        }
        return cal
    }

    public static func currentWeekdayIndex(date: Date = Date(), timeZoneIdentifier: String? = nil, calendar: Calendar? = nil) -> Int {
        let cal = calendar ?? Self.calendar(timeZoneIdentifier: timeZoneIdentifier)
        // Calendar weekday: 1=Sun, 2=Mon, ..., 7=Sat -> 0=Mon..6=Sun
        let wd = cal.component(.weekday, from: date)
        return (wd + 5) % 7
    }

    public static func currentMinuteOfDay(date: Date = Date(), timeZoneIdentifier: String? = nil, calendar: Calendar? = nil) -> Int {
        let cal = calendar ?? Self.calendar(timeZoneIdentifier: timeZoneIdentifier)
        return cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
    }
}
