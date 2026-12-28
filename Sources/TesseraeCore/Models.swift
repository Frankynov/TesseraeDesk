import Foundation

// MARK: - Canonical Lineups View (/decks/view.json)

public struct LineupsViewPayload: Codable, Sendable, Equatable {
    public var now: NowInfo
    public var selectedDay: Int
    public var foldDefault: Bool
    public var lineupCount: Int
    public var displays: [DisplayView]
    public var unassigned: [LineupSummary]
    public var schemaVersion: Int
    public var timeCycle: String

    enum CodingKeys: String, CodingKey {
        case now
        case selectedDay = "selected_day"
        case foldDefault = "fold_default"
        case lineupCount = "lineup_count"
        case displays
        case unassigned
        case schemaVersion = "schema_version"
        case timeCycle = "time_cycle"
    }

    public init(
        now: NowInfo,
        selectedDay: Int,
        foldDefault: Bool = true,
        lineupCount: Int,
        displays: [DisplayView],
        unassigned: [LineupSummary] = [],
        schemaVersion: Int = 1,
        timeCycle: String = "h23"
    ) {
        self.now = now
        self.selectedDay = selectedDay
        self.foldDefault = foldDefault
        self.lineupCount = lineupCount
        self.displays = displays
        self.unassigned = unassigned
        self.schemaVersion = schemaVersion
        self.timeCycle = timeCycle
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.now = try c.decodeIfPresent(NowInfo.self, forKey: .now) ?? NowInfo(day: 0, minute: 0, label: "--:--")
        self.selectedDay = try c.decodeIfPresent(Int.self, forKey: .selectedDay) ?? 0
        self.foldDefault = try c.decodeIfPresent(Bool.self, forKey: .foldDefault) ?? true
        self.lineupCount = try c.decodeIfPresent(Int.self, forKey: .lineupCount) ?? 0
        self.displays = try c.decodeIfPresent([DisplayView].self, forKey: .displays) ?? []
        self.unassigned = try c.decodeIfPresent([LineupSummary].self, forKey: .unassigned) ?? []
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.timeCycle = try c.decodeIfPresent(String.self, forKey: .timeCycle) ?? "h23"
    }
}

public struct NowInfo: Codable, Sendable, Equatable {
    public var epoch: Double
    public var iso: String
    public var day: Int // decoded from "weekday" (fallback "day")
    public var minute: Int
    public var label: String // decoded from "hhmm" (fallback "label")
    public var tz: String

    enum CodingKeys: String, CodingKey {
        case epoch, iso, weekday, day, minute, hhmm, label, tz
    }

    public init(day: Int, minute: Int, label: String, tz: String = "", epoch: Double = 0, iso: String = "") {
        self.epoch = epoch
        self.iso = iso
        self.day = day
        self.minute = minute
        self.label = label
        self.tz = tz
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.epoch = (try? c.decodeIfPresent(Double.self, forKey: .epoch)) ?? 0
        self.iso = (try? c.decodeIfPresent(String.self, forKey: .iso)) ?? ""
        self.day = (try? c.decodeIfPresent(Int.self, forKey: .weekday))
            ?? (try? c.decodeIfPresent(Int.self, forKey: .day))
            ?? 0
        self.minute = (try? c.decodeIfPresent(Int.self, forKey: .minute)) ?? 0
        self.label = (try? c.decodeIfPresent(String.self, forKey: .hhmm))
            ?? (try? c.decodeIfPresent(String.self, forKey: .label))
            ?? "--:--"
        self.tz = (try? c.decodeIfPresent(String.self, forKey: .tz)) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(epoch, forKey: .epoch)
        try c.encode(iso, forKey: .iso)
        try c.encode(day, forKey: .weekday)
        try c.encode(minute, forKey: .minute)
        try c.encode(label, forKey: .hhmm)
        try c.encode(tz, forKey: .tz)
    }
}

public struct DisplayLinkInfo: Codable, Sendable, Equatable {
    public var mode: String     // "connected" | "sleeps" | "unknown"
    public var connected: Bool
    public var live: Bool
    public var label: String
    public var title: String
    public var checkinMinutes: Int?
    public var nextCheckin: String?

    public var state: String {
        let lowerLabel = label.lowercased()
        if lowerLabel == "offline" { return "offline" }
        if lowerLabel.hasPrefix("checked in ") && (lowerLabel.contains("h ago") || lowerLabel.contains("d ago")) {
            return "stale"
        }
        if live || connected { return "live" }
        if mode == "sleeps" { return "sleeping" }
        return mode.isEmpty ? "unknown" : mode
    }

    enum CodingKeys: String, CodingKey {
        case mode, connected, live, label, title
        case checkinMinutes = "checkin_minutes"
        case nextCheckin = "next_checkin"
        case state
    }

    public init(
        state: String = "unknown",
        label: String = "",
        title: String = "",
        mode: String? = nil,
        connected: Bool? = nil,
        live: Bool? = nil,
        checkinMinutes: Int? = nil,
        nextCheckin: String? = nil
    ) {
        let resolvedMode = mode ?? (state == "live" ? "connected" : (state == "sleeping" ? "sleeps" : state))
        self.mode = resolvedMode
        self.connected = connected ?? (state == "live" || state == "online" || state == "connected")
        self.live = live ?? (state == "live" || state == "online")
        self.label = label
        self.title = title
        self.checkinMinutes = checkinMinutes
        self.nextCheckin = nextCheckin
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacyState = (try? c.decodeIfPresent(String.self, forKey: .state)) ?? ""
        self.mode = (try? c.decodeIfPresent(String.self, forKey: .mode)) ?? (legacyState.isEmpty ? "unknown" : legacyState)
        self.connected = (try? c.decodeIfPresent(Bool.self, forKey: .connected)) ?? (legacyState == "live" || legacyState == "online")
        self.live = (try? c.decodeIfPresent(Bool.self, forKey: .live)) ?? (legacyState == "live" || legacyState == "online")
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.checkinMinutes = try? c.decodeIfPresent(Int.self, forKey: .checkinMinutes)
        self.nextCheckin = try? c.decodeIfPresent(String.self, forKey: .nextCheckin)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
        try c.encode(connected, forKey: .connected)
        try c.encode(live, forKey: .live)
        try c.encode(label, forKey: .label)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(checkinMinutes, forKey: .checkinMinutes)
        try c.encodeIfPresent(nextCheckin, forKey: .nextCheckin)
    }
}

public struct PauseInfo: Codable, Sendable, Equatable {
    public var start: String
    public var end: String
    public var label: String
    public var title: String
    public var startMin: Int
    public var endMin: Int
    public var days: [Bool]
    public var allDay: [Bool]

    enum CodingKeys: String, CodingKey {
        case start, end, label, title
        case startMin = "start_min"
        case endMin = "end_min"
        case days
        case allDay = "all_day"
    }

    public init(
        label: String,
        startMin: Int,
        endMin: Int,
        start: String = "",
        end: String = "",
        title: String = "",
        days: [Bool] = [],
        allDay: [Bool] = []
    ) {
        self.start = start
        self.end = end
        self.label = label
        self.title = title
        self.startMin = startMin
        self.endMin = endMin
        self.days = days
        self.allDay = allDay
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.start = (try? c.decodeIfPresent(String.self, forKey: .start)) ?? ""
        self.end = (try? c.decodeIfPresent(String.self, forKey: .end)) ?? ""
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.startMin = (try? c.decodeIfPresent(Int.self, forKey: .startMin)) ?? 0
        self.endMin = (try? c.decodeIfPresent(Int.self, forKey: .endMin)) ?? 0
        self.days = (try? c.decodeIfPresent([Bool].self, forKey: .days)) ?? []
        self.allDay = (try? c.decodeIfPresent([Bool].self, forKey: .allDay)) ?? []
    }
}

public struct ScreenInfo: Codable, Sendable, Equatable {
    public var dashboardId: String?
    public var name: String
    public var thumbUrl: String
    public var width: Int
    public var height: Int
    public var orientation: String
    public var since: String?
    public var missing: Bool

    public var sentLabel: String { since ?? "" }
    public var ageLabel: String { since.map { "since \($0)" } ?? "" }

    enum CodingKeys: String, CodingKey {
        case dashboardId = "dashboard_id"
        case name
        case thumbUrl = "thumb_url"
        case width, height, orientation, since, missing
    }

    public init(
        dashboardId: String? = nil,
        name: String,
        thumbUrl: String = "",
        width: Int = 0,
        height: Int = 0,
        orientation: String = "l",
        since: String? = nil,
        missing: Bool = false
    ) {
        self.dashboardId = dashboardId
        self.name = name
        self.thumbUrl = thumbUrl
        self.width = width
        self.height = height
        self.orientation = orientation
        self.since = since
        self.missing = missing
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dashboardId = try? c.decodeIfPresent(String.self, forKey: .dashboardId)
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.thumbUrl = (try? c.decodeIfPresent(String.self, forKey: .thumbUrl)) ?? ""
        self.width = (try? c.decodeIfPresent(Int.self, forKey: .width)) ?? 0
        self.height = (try? c.decodeIfPresent(Int.self, forKey: .height)) ?? 0
        self.orientation = (try? c.decodeIfPresent(String.self, forKey: .orientation)) ?? "l"
        self.since = try? c.decodeIfPresent(String.self, forKey: .since)
        self.missing = (try? c.decodeIfPresent(Bool.self, forKey: .missing)) ?? false
    }
}

public struct FrameInfo: Codable, Sendable, Equatable {
    public var label: String
    public var thumbUrl: String
    public var since: String?
    public var title: String

    enum CodingKeys: String, CodingKey {
        case label
        case thumbUrl = "thumb_url"
        case since, title
    }

    public init(label: String = "", thumbUrl: String = "", since: String? = nil, title: String = "") {
        self.label = label
        self.thumbUrl = thumbUrl
        self.since = since
        self.title = title
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.thumbUrl = (try? c.decodeIfPresent(String.self, forKey: .thumbUrl)) ?? ""
        self.since = try? c.decodeIfPresent(String.self, forKey: .since)
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
    }
}

public struct ScheduledInfo: Codable, Sendable, Equatable {
    public var lineupId: String
    public var lineupName: String
    public var stepIndex: Int
    public var stepsTotal: Int
    public var dashboardId: String?
    public var name: String
    public var since: String
    public var holding: Bool

    enum CodingKeys: String, CodingKey {
        case lineupId = "lineup_id"
        case lineupName = "lineup_name"
        case stepIndex = "step_index"
        case stepsTotal = "steps_total"
        case dashboardId = "dashboard_id"
        case name, since, holding
    }

    public init(
        name: String,
        lineupName: String = "",
        dashboardId: String? = nil,
        lineupId: String = "",
        stepIndex: Int = 0,
        stepsTotal: Int = 0,
        since: String = "",
        holding: Bool = false
    ) {
        self.lineupId = lineupId
        self.lineupName = lineupName
        self.stepIndex = stepIndex
        self.stepsTotal = stepsTotal
        self.dashboardId = dashboardId
        self.name = name
        self.since = since
        self.holding = holding
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lineupId = (try? c.decodeIfPresent(String.self, forKey: .lineupId)) ?? ""
        self.lineupName = (try? c.decodeIfPresent(String.self, forKey: .lineupName)) ?? ""
        self.stepIndex = (try? c.decodeIfPresent(Int.self, forKey: .stepIndex)) ?? 0
        self.stepsTotal = (try? c.decodeIfPresent(Int.self, forKey: .stepsTotal)) ?? 0
        self.dashboardId = try? c.decodeIfPresent(String.self, forKey: .dashboardId)
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.since = (try? c.decodeIfPresent(String.self, forKey: .since)) ?? ""
        self.holding = (try? c.decodeIfPresent(Bool.self, forKey: .holding)) ?? false
    }
}

public struct QueuedInfo: Codable, Sendable, Equatable {
    public var dashboardId: String
    public var name: String
    public var sentAt: String
    public var lands: String
    public var landsEpoch: Double?

    enum CodingKeys: String, CodingKey {
        case dashboardId = "dashboard_id"
        case name
        case sentAt = "sent_at"
        case lands
        case landsEpoch = "lands_epoch"
    }

    public init(dashboardId: String = "", name: String = "", sentAt: String = "", lands: String = "", landsEpoch: Double? = nil) {
        self.dashboardId = dashboardId
        self.name = name
        self.sentAt = sentAt
        self.lands = lands
        self.landsEpoch = landsEpoch
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dashboardId = (try? c.decodeIfPresent(String.self, forKey: .dashboardId)) ?? ""
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.sentAt = (try? c.decodeIfPresent(String.self, forKey: .sentAt)) ?? ""
        self.lands = (try? c.decodeIfPresent(String.self, forKey: .lands)) ?? ""
        self.landsEpoch = try? c.decodeIfPresent(Double.self, forKey: .landsEpoch)
    }
}

public struct QueuedThumbInfo: Codable, Sendable, Equatable {
    public var name: String
    public var thumbUrl: String
    public var aspect: String
    public var orientation: String
    public var label: String
    public var title: String

    enum CodingKeys: String, CodingKey {
        case name
        case thumbUrl = "thumb_url"
        case aspect, orientation, label, title
    }

    public init(name: String = "", thumbUrl: String = "", aspect: String = "", orientation: String = "l", label: String = "", title: String = "") {
        self.name = name
        self.thumbUrl = thumbUrl
        self.aspect = aspect
        self.orientation = orientation
        self.label = label
        self.title = title
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.thumbUrl = (try? c.decodeIfPresent(String.self, forKey: .thumbUrl)) ?? ""
        self.aspect = (try? c.decodeIfPresent(String.self, forKey: .aspect)) ?? ""
        self.orientation = (try? c.decodeIfPresent(String.self, forKey: .orientation)) ?? "l"
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
    }
}

public struct NextUpdateInfo: Codable, Sendable, Equatable {
    public var dashboardId: String
    public var name: String
    public var lineupId: String?
    public var atEpoch: Double?
    public var atLabel: String
    public var pushAtLabel: String
    public var reason: String
    public var text: String
    public var warn: Bool
    public var held: Bool
    public var fromLabel: String
    public var pct: Int
    public var inLabel: String
    public var thenText: String?

    public var label: String {
        if !atLabel.isEmpty && !inLabel.isEmpty { return "\(atLabel) (\(inLabel))" }
        if !atLabel.isEmpty { return atLabel }
        if !text.isEmpty { return text }
        return ""
    }

    enum CodingKeys: String, CodingKey {
        case dashboardId = "dashboard_id"
        case name
        case lineupId = "lineup_id"
        case atEpoch = "at_epoch"
        case atLabel = "at_label"
        case pushAtLabel = "push_at_label"
        case reason, text, warn, held
        case fromLabel = "from_label"
        case pct
        case inLabel = "in_label"
        case thenText = "then_text"
    }

    public init(
        atLabel: String = "",
        inLabel: String = "",
        name: String = "",
        text: String = "",
        dashboardId: String = "",
        lineupId: String? = nil,
        atEpoch: Double? = nil,
        pushAtLabel: String = "",
        reason: String = "",
        warn: Bool = false,
        held: Bool = false,
        fromLabel: String = "",
        pct: Int = 0,
        thenText: String? = nil
    ) {
        self.dashboardId = dashboardId
        self.name = name
        self.lineupId = lineupId
        self.atEpoch = atEpoch
        self.atLabel = atLabel
        self.pushAtLabel = pushAtLabel
        self.reason = reason
        self.text = text
        self.warn = warn
        self.held = held
        self.fromLabel = fromLabel
        self.pct = pct
        self.inLabel = inLabel
        self.thenText = thenText
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dashboardId = (try? c.decodeIfPresent(String.self, forKey: .dashboardId)) ?? ""
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.lineupId = try? c.decodeIfPresent(String.self, forKey: .lineupId)
        self.atEpoch = try? c.decodeIfPresent(Double.self, forKey: .atEpoch)
        self.atLabel = (try? c.decodeIfPresent(String.self, forKey: .atLabel)) ?? ""
        self.pushAtLabel = (try? c.decodeIfPresent(String.self, forKey: .pushAtLabel)) ?? ""
        self.reason = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? ""
        self.text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        self.warn = (try? c.decodeIfPresent(Bool.self, forKey: .warn)) ?? false
        self.held = (try? c.decodeIfPresent(Bool.self, forKey: .held)) ?? false
        self.fromLabel = (try? c.decodeIfPresent(String.self, forKey: .fromLabel)) ?? ""
        self.pct = (try? c.decodeIfPresent(Int.self, forKey: .pct)) ?? 0
        self.inLabel = (try? c.decodeIfPresent(String.self, forKey: .inLabel)) ?? ""
        self.thenText = try? c.decodeIfPresent(String.self, forKey: .thenText)
    }
}

public struct NextLinePart: Codable, Sendable, Equatable {
    public var text: String
    public var dashboardId: String?

    enum CodingKeys: String, CodingKey {
        case text
        case dashboardId = "dashboard_id"
    }

    public init(text: String, dashboardId: String? = nil) {
        self.text = text
        self.dashboardId = dashboardId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        self.dashboardId = try? c.decodeIfPresent(String.self, forKey: .dashboardId)
    }
}

public struct NextLineView: Codable, Sendable, Equatable {
    public var before: String
    public var at: String
    public var after: String
    public var title: String
    public var beforeParts: [NextLinePart]

    public var text: String {
        [before, at, after].filter { !$0.isEmpty }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    enum CodingKeys: String, CodingKey {
        case before, at, after, title
        case beforeParts = "before_parts"
    }

    public init(before: String = "", at: String = "", after: String = "", title: String = "", beforeParts: [NextLinePart] = []) {
        self.before = before
        self.at = at
        self.after = after
        self.title = title
        self.beforeParts = beforeParts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.before = (try? c.decodeIfPresent(String.self, forKey: .before)) ?? ""
        self.at = (try? c.decodeIfPresent(String.self, forKey: .at)) ?? ""
        self.after = (try? c.decodeIfPresent(String.self, forKey: .after)) ?? ""
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.beforeParts = (try? c.decodeIfPresent([NextLinePart].self, forKey: .beforeParts)) ?? []
    }
}

public struct TimelineSegment: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(lineupId)-\(startMin)-\(endMin)-\(lane)" }
    public var lineupId: String
    public var lineupName: String
    public var kind: String
    public var startMin: Double
    public var endMin: Double
    public var leftPct: Double
    public var widthPct: Double
    public var colorIndex: Int
    public var live: Bool
    public var planned: Bool
    public var lane: Int
    public var state: String
    public var label: String
    public var title: String

    enum CodingKeys: String, CodingKey {
        case lineupId = "lineup_id"
        case lineupName = "lineup_name"
        case kind
        case startMin = "start_min"
        case endMin = "end_min"
        case leftPct = "left_pct"
        case widthPct = "width_pct"
        case colorIndex = "color_index"
        case live, planned, lane, state, label, title
    }

    public init(
        lineupId: String,
        lineupName: String = "",
        kind: String = "cycle",
        startMin: Double,
        endMin: Double,
        leftPct: Double = 0,
        widthPct: Double = 0,
        colorIndex: Int = 0,
        live: Bool = false,
        planned: Bool = false,
        lane: Int = 0,
        state: String = "",
        label: String = "",
        title: String = ""
    ) {
        self.lineupId = lineupId
        self.lineupName = lineupName
        self.kind = kind
        self.startMin = startMin
        self.endMin = endMin
        self.leftPct = leftPct
        self.widthPct = widthPct
        self.colorIndex = colorIndex
        self.live = live
        self.planned = planned
        self.lane = lane
        self.state = state
        self.label = label
        self.title = title
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lineupId = (try? c.decodeIfPresent(String.self, forKey: .lineupId)) ?? ""
        self.lineupName = (try? c.decodeIfPresent(String.self, forKey: .lineupName)) ?? ""
        self.kind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? "cycle"
        self.startMin = (try? c.decodeIfPresent(Double.self, forKey: .startMin)) ?? 0
        self.endMin = (try? c.decodeIfPresent(Double.self, forKey: .endMin)) ?? 0
        self.leftPct = (try? c.decodeIfPresent(Double.self, forKey: .leftPct)) ?? 0
        self.widthPct = (try? c.decodeIfPresent(Double.self, forKey: .widthPct)) ?? 0
        self.colorIndex = (try? c.decodeIfPresent(Int.self, forKey: .colorIndex)) ?? 0
        self.live = (try? c.decodeIfPresent(Bool.self, forKey: .live)) ?? false
        self.planned = (try? c.decodeIfPresent(Bool.self, forKey: .planned)) ?? false
        self.lane = (try? c.decodeIfPresent(Int.self, forKey: .lane)) ?? 0
        self.state = (try? c.decodeIfPresent(String.self, forKey: .state)) ?? ""
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
    }
}

public struct PauseSegment: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(startMin)-\(endMin)" }
    public var startMin: Double
    public var endMin: Double
    public var leftPct: Double
    public var widthPct: Double
    public var title: String

    public var label: String { title }

    enum CodingKeys: String, CodingKey {
        case startMin = "start_min"
        case endMin = "end_min"
        case leftPct = "left_pct"
        case widthPct = "width_pct"
        case title, label
    }

    public init(startMin: Double, endMin: Double, leftPct: Double = 0, widthPct: Double = 0, title: String = "") {
        self.startMin = startMin
        self.endMin = endMin
        self.leftPct = leftPct
        self.widthPct = widthPct
        self.title = title
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.startMin = (try? c.decodeIfPresent(Double.self, forKey: .startMin)) ?? 0
        self.endMin = (try? c.decodeIfPresent(Double.self, forKey: .endMin)) ?? 0
        self.leftPct = (try? c.decodeIfPresent(Double.self, forKey: .leftPct)) ?? 0
        self.widthPct = (try? c.decodeIfPresent(Double.self, forKey: .widthPct)) ?? 0
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title))
            ?? (try? c.decodeIfPresent(String.self, forKey: .label))
            ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(startMin, forKey: .startMin)
        try c.encode(endMin, forKey: .endMin)
        try c.encode(leftPct, forKey: .leftPct)
        try c.encode(widthPct, forKey: .widthPct)
        try c.encode(title, forKey: .title)
    }
}

public struct DayBarView: Codable, Sendable, Equatable {
    public var day: Int // decoded from "weekday" (fallback "day")
    public var abbr: String // decoded from "label" (fallback "abbr")
    public var relative: String
    public var isToday: Bool
    public var nowMin: Int?
    public var nowPct: Double?
    public var nowLabel: String?
    public var segments: [TimelineSegment]
    public var pauses: [PauseSegment] // decoded from "pause" (fallback "pauses")
    public var lanes: Int

    enum CodingKeys: String, CodingKey {
        case weekday, day, label, abbr, relative
        case isToday = "is_today"
        case nowMin = "now_min"
        case nowPct = "now_pct"
        case nowLabel = "now_label"
        case segments, pause, pauses, lanes
    }

    public init(
        day: Int,
        abbr: String,
        relative: String = "",
        isToday: Bool = false,
        nowMin: Int? = nil,
        nowPct: Double? = nil,
        nowLabel: String? = nil,
        segments: [TimelineSegment] = [],
        pauses: [PauseSegment] = [],
        lanes: Int = 1
    ) {
        self.day = day
        self.abbr = abbr
        self.relative = relative
        self.isToday = isToday
        self.nowMin = nowMin
        self.nowPct = nowPct
        self.nowLabel = nowLabel
        self.segments = segments
        self.pauses = pauses
        self.lanes = lanes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.day = (try? c.decodeIfPresent(Int.self, forKey: .weekday))
            ?? (try? c.decodeIfPresent(Int.self, forKey: .day))
            ?? 0
        self.abbr = (try? c.decodeIfPresent(String.self, forKey: .label))
            ?? (try? c.decodeIfPresent(String.self, forKey: .abbr))
            ?? ""
        self.relative = (try? c.decodeIfPresent(String.self, forKey: .relative)) ?? ""
        self.isToday = (try? c.decodeIfPresent(Bool.self, forKey: .isToday)) ?? false
        self.nowMin = try? c.decodeIfPresent(Int.self, forKey: .nowMin)
        self.nowPct = try? c.decodeIfPresent(Double.self, forKey: .nowPct)
        self.nowLabel = try? c.decodeIfPresent(String.self, forKey: .nowLabel)
        self.segments = (try? c.decodeIfPresent([TimelineSegment].self, forKey: .segments)) ?? []
        self.pauses = (try? c.decodeIfPresent([PauseSegment].self, forKey: .pause))
            ?? (try? c.decodeIfPresent([PauseSegment].self, forKey: .pauses))
            ?? []
        self.lanes = (try? c.decodeIfPresent(Int.self, forKey: .lanes)) ?? 1
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(day, forKey: .weekday)
        try c.encode(abbr, forKey: .label)
        try c.encode(relative, forKey: .relative)
        try c.encode(isToday, forKey: .isToday)
        try c.encodeIfPresent(nowMin, forKey: .nowMin)
        try c.encodeIfPresent(nowPct, forKey: .nowPct)
        try c.encodeIfPresent(nowLabel, forKey: .nowLabel)
        try c.encode(segments, forKey: .segments)
        try c.encode(pauses, forKey: .pause)
        try c.encode(lanes, forKey: .lanes)
    }
}

public struct DisplayView: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var icon: String
    public var orientation: String
    public var width: Int
    public var height: Int
    public var sizeLabel: String
    public var spec: String
    public var link: DisplayLinkInfo
    public var pause: PauseInfo?
    public var refreshesToday: Int
    public var onScreen: ScreenInfo?
    public var onScreenKnown: Bool
    public var scheduled: ScheduledInfo?
    public var inSync: Bool
    public var queued: QueuedInfo?
    public var queuedThumb: QueuedThumbInfo?
    public var nextUpdate: NextUpdateInfo?
    public var nextLine: NextLineView
    public var showTitle: String
    public var showSuffix: String
    public var showLineupName: String
    public var showNote: String
    public var statusTitle: String
    public var pushLands: String
    public var selectedDay: Int
    public var day: DayBarView
    public var week: [DayBarView]
    public var lineups: [LineupSummary]
    public var frame: FrameInfo?
    public var nothingSent: Bool
    public var gamut: String
    public var greyLevels: Int

    enum CodingKeys: String, CodingKey {
        case id, name, icon, orientation, width, height
        case sizeLabel = "size_label"
        case spec, link, pause
        case refreshesToday = "refreshes_today"
        case onScreen = "on_screen"
        case onScreenKnown = "on_screen_known"
        case scheduled
        case inSync = "in_sync"
        case queued
        case queuedThumb = "queued_thumb"
        case nextUpdate = "next_update"
        case nextLine = "next_line"
        case showTitle = "show_title"
        case showSuffix = "show_suffix"
        case showLineupName = "show_lineup_name"
        case showNote = "show_note"
        case statusTitle = "status_title"
        case pushLands = "push_lands"
        case selectedDay = "selected_day"
        case day, week, lineups, frame
        case nothingSent = "nothing_sent"
        case gamut
        case greyLevels = "grey_levels"
    }

    public init(
        id: String,
        name: String,
        icon: String = "monitor",
        orientation: String = "l",
        width: Int = 800,
        height: Int = 480,
        sizeLabel: String = "800×480",
        spec: String = "",
        link: DisplayLinkInfo = DisplayLinkInfo(),
        pause: PauseInfo? = nil,
        refreshesToday: Int = 0,
        onScreen: ScreenInfo? = nil,
        onScreenKnown: Bool = true,
        scheduled: ScheduledInfo? = nil,
        inSync: Bool = true,
        queued: QueuedInfo? = nil,
        queuedThumb: QueuedThumbInfo? = nil,
        nextUpdate: NextUpdateInfo? = nil,
        nextLine: NextLineView = NextLineView(),
        showTitle: String = "",
        showSuffix: String = "",
        showLineupName: String = "",
        showNote: String = "",
        statusTitle: String = "",
        pushLands: String = "",
        selectedDay: Int = 0,
        day: DayBarView = DayBarView(day: 0, abbr: "Mon"),
        week: [DayBarView] = [],
        lineups: [LineupSummary] = [],
        frame: FrameInfo? = nil,
        nothingSent: Bool = false,
        gamut: String = "color",
        greyLevels: Int = 0
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.orientation = orientation
        self.width = width
        self.height = height
        self.sizeLabel = sizeLabel
        self.spec = spec
        self.link = link
        self.pause = pause
        self.refreshesToday = refreshesToday
        self.onScreen = onScreen
        self.onScreenKnown = onScreenKnown
        self.scheduled = scheduled
        self.inSync = inSync
        self.queued = queued
        self.queuedThumb = queuedThumb
        self.nextUpdate = nextUpdate
        self.nextLine = nextLine
        self.showTitle = showTitle
        self.showSuffix = showSuffix
        self.showLineupName = showLineupName
        self.showNote = showNote
        self.statusTitle = statusTitle
        self.pushLands = pushLands
        self.selectedDay = selectedDay
        self.day = day
        self.week = week
        self.lineups = lineups
        self.frame = frame
        self.nothingSent = nothingSent
        self.gamut = gamut
        self.greyLevels = greyLevels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? id
        self.icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "monitor"
        self.orientation = try c.decodeIfPresent(String.self, forKey: .orientation) ?? "l"
        self.width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
        self.height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
        self.sizeLabel = try c.decodeIfPresent(String.self, forKey: .sizeLabel) ?? "\(width)×\(height)"
        self.spec = try c.decodeIfPresent(String.self, forKey: .spec) ?? ""
        self.link = try c.decodeIfPresent(DisplayLinkInfo.self, forKey: .link) ?? DisplayLinkInfo()
        self.pause = try c.decodeIfPresent(PauseInfo.self, forKey: .pause)
        self.refreshesToday = try c.decodeIfPresent(Int.self, forKey: .refreshesToday) ?? 0
        self.onScreen = try c.decodeIfPresent(ScreenInfo.self, forKey: .onScreen)
        self.onScreenKnown = try c.decodeIfPresent(Bool.self, forKey: .onScreenKnown) ?? true
        self.scheduled = try c.decodeIfPresent(ScheduledInfo.self, forKey: .scheduled)
        self.inSync = try c.decodeIfPresent(Bool.self, forKey: .inSync) ?? true
        self.queued = try c.decodeIfPresent(QueuedInfo.self, forKey: .queued)
        self.queuedThumb = try c.decodeIfPresent(QueuedThumbInfo.self, forKey: .queuedThumb)
        self.nextUpdate = try c.decodeIfPresent(NextUpdateInfo.self, forKey: .nextUpdate)
        self.nextLine = try c.decodeIfPresent(NextLineView.self, forKey: .nextLine) ?? NextLineView()
        self.showTitle = try c.decodeIfPresent(String.self, forKey: .showTitle) ?? ""
        self.showSuffix = try c.decodeIfPresent(String.self, forKey: .showSuffix) ?? ""
        self.showLineupName = try c.decodeIfPresent(String.self, forKey: .showLineupName) ?? ""
        self.showNote = try c.decodeIfPresent(String.self, forKey: .showNote) ?? ""
        self.statusTitle = try c.decodeIfPresent(String.self, forKey: .statusTitle) ?? ""
        self.pushLands = try c.decodeIfPresent(String.self, forKey: .pushLands) ?? ""
        self.selectedDay = try c.decodeIfPresent(Int.self, forKey: .selectedDay) ?? 0
        self.day = try c.decodeIfPresent(DayBarView.self, forKey: .day) ?? DayBarView(day: 0, abbr: "Mon")
        self.week = try c.decodeIfPresent([DayBarView].self, forKey: .week) ?? []
        self.lineups = try c.decodeIfPresent([LineupSummary].self, forKey: .lineups) ?? []
        self.frame = try c.decodeIfPresent(FrameInfo.self, forKey: .frame)
        self.nothingSent = try c.decodeIfPresent(Bool.self, forKey: .nothingSent) ?? false
        self.gamut = try c.decodeIfPresent(String.self, forKey: .gamut) ?? "color"
        self.greyLevels = try c.decodeIfPresent(Int.self, forKey: .greyLevels) ?? 0
    }

    public var isPortrait: Bool { height > width }
    public var aspectRatio: Double {
        guard width > 0, height > 0 else { return 1.6 }
        return Double(width) / Double(height)
    }

    public var isOnline: Bool {
        let s = link.state.lowercased()
        return s == "live" || s == "online" || s == "ok" || s == "sleeping" || s == "idle" || s == "connected"
    }

    public var previewThumbURL: String? {
        if let u = onScreen?.thumbUrl, !u.isEmpty { return u }
        if let u = frame?.thumbUrl, !u.isEmpty { return u }
        return nil
    }
}

public struct LineupWindowView: Codable, Sendable, Equatable {
    public var label: String
    public var start: String
    public var end: String?
    public var startMin: Int
    public var endMin: Int
    public var isPoint: Bool
    public var wraps: Bool
    public var overlapsPause: Bool
    public var pauseTitle: String?
    public var editable: Bool

    enum CodingKeys: String, CodingKey {
        case label, start, end
        case startMin = "start_min"
        case endMin = "end_min"
        case isPoint = "is_point"
        case wraps
        case overlapsPause = "overlaps_pause"
        case pauseTitle = "pause_title"
        case editable
    }

    public init(
        label: String = "",
        start: String = "00:00",
        end: String? = "24:00",
        startMin: Int = 0,
        endMin: Int = 1440,
        isPoint: Bool = false,
        wraps: Bool = false,
        overlapsPause: Bool = false,
        pauseTitle: String? = nil,
        editable: Bool = true
    ) {
        self.label = label
        self.start = start
        self.end = end
        self.startMin = startMin
        self.endMin = endMin
        self.isPoint = isPoint
        self.wraps = wraps
        self.overlapsPause = overlapsPause
        self.pauseTitle = pauseTitle
        self.editable = editable
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.start = (try? c.decodeIfPresent(String.self, forKey: .start)) ?? "00:00"
        self.end = try? c.decodeIfPresent(String.self, forKey: .end)
        self.startMin = (try? c.decodeIfPresent(Int.self, forKey: .startMin)) ?? 0
        self.endMin = (try? c.decodeIfPresent(Int.self, forKey: .endMin)) ?? 1440
        self.isPoint = (try? c.decodeIfPresent(Bool.self, forKey: .isPoint)) ?? false
        self.wraps = (try? c.decodeIfPresent(Bool.self, forKey: .wraps)) ?? false
        self.overlapsPause = (try? c.decodeIfPresent(Bool.self, forKey: .overlapsPause)) ?? false
        self.pauseTitle = try? c.decodeIfPresent(String.self, forKey: .pauseTitle)
        self.editable = (try? c.decodeIfPresent(Bool.self, forKey: .editable)) ?? true
    }
}

public struct StepSummary: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(index)-\(dashboardId)" }
    public var index: Int
    public var position: String
    public var dashboardId: String
    public var name: String
    public var thumbUrl: String
    public var width: Int
    public var height: Int
    public var dwellMinutes: Int
    public var conditional: Bool
    public var current: Bool
    public var next: Bool
    public var queued: Bool
    public var onScreen: Bool
    public var missing: Bool
    public var offDisplay: Bool
    public var offDisplayNote: String
    public var condLabel: String
    public var condTitle: String
    public var condOk: Bool?
    public var fallback: Bool
    public var never: Bool
    public var neverTitle: String
    public var reason: String
    public var reasonKind: String

    enum CodingKeys: String, CodingKey {
        case index, position
        case dashboardId = "dashboard_id"
        case name
        case thumbUrl = "thumb_url"
        case width, height
        case dwellMinutes = "dwell_minutes"
        case conditional, current, next, queued
        case onScreen = "on_screen"
        case missing
        case offDisplay = "off_display"
        case offDisplayNote = "off_display_note"
        case condLabel = "cond_label"
        case condTitle = "cond_title"
        case condOk = "cond_ok"
        case fallback, never
        case neverTitle = "never_title"
        case reason
        case reasonKind = "reason_kind"
    }

    public init(
        index: Int,
        position: String = "",
        dashboardId: String,
        name: String,
        thumbUrl: String = "",
        width: Int = 800,
        height: Int = 480,
        dwellMinutes: Int = 15,
        conditional: Bool = false,
        current: Bool = false,
        next: Bool = false,
        queued: Bool = false,
        onScreen: Bool = false,
        missing: Bool = false,
        offDisplay: Bool = false,
        offDisplayNote: String = "",
        condLabel: String = "",
        condTitle: String = "",
        condOk: Bool? = nil,
        fallback: Bool = false,
        never: Bool = false,
        neverTitle: String = "",
        reason: String = "",
        reasonKind: String = ""
    ) {
        self.index = index
        self.position = position
        self.dashboardId = dashboardId
        self.name = name
        self.thumbUrl = thumbUrl
        self.width = width
        self.height = height
        self.dwellMinutes = dwellMinutes
        self.conditional = conditional
        self.current = current
        self.next = next
        self.queued = queued
        self.onScreen = onScreen
        self.missing = missing
        self.offDisplay = offDisplay
        self.offDisplayNote = offDisplayNote
        self.condLabel = condLabel
        self.condTitle = condTitle
        self.condOk = condOk
        self.fallback = fallback
        self.never = never
        self.neverTitle = neverTitle
        self.reason = reason
        self.reasonKind = reasonKind
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.index = try c.decodeIfPresent(Int.self, forKey: .index) ?? 0
        self.position = try c.decodeIfPresent(String.self, forKey: .position) ?? ""
        self.dashboardId = try c.decodeIfPresent(String.self, forKey: .dashboardId) ?? ""
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? dashboardId
        self.thumbUrl = try c.decodeIfPresent(String.self, forKey: .thumbUrl) ?? ""
        self.width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
        self.height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
        self.dwellMinutes = try c.decodeIfPresent(Int.self, forKey: .dwellMinutes) ?? 15
        self.conditional = try c.decodeIfPresent(Bool.self, forKey: .conditional) ?? false
        self.current = try c.decodeIfPresent(Bool.self, forKey: .current) ?? false
        self.next = try c.decodeIfPresent(Bool.self, forKey: .next) ?? false
        self.queued = try c.decodeIfPresent(Bool.self, forKey: .queued) ?? false
        self.onScreen = try c.decodeIfPresent(Bool.self, forKey: .onScreen) ?? false
        self.missing = try c.decodeIfPresent(Bool.self, forKey: .missing) ?? false
        self.offDisplay = try c.decodeIfPresent(Bool.self, forKey: .offDisplay) ?? false
        self.offDisplayNote = try c.decodeIfPresent(String.self, forKey: .offDisplayNote) ?? ""
        self.condLabel = try c.decodeIfPresent(String.self, forKey: .condLabel) ?? ""
        self.condTitle = try c.decodeIfPresent(String.self, forKey: .condTitle) ?? ""
        self.condOk = try c.decodeIfPresent(Bool.self, forKey: .condOk)
        self.fallback = try c.decodeIfPresent(Bool.self, forKey: .fallback) ?? false
        self.never = try c.decodeIfPresent(Bool.self, forKey: .never) ?? false
        self.neverTitle = try c.decodeIfPresent(String.self, forKey: .neverTitle) ?? ""
        self.reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? ""
        self.reasonKind = try c.decodeIfPresent(String.self, forKey: .reasonKind) ?? ""
    }
}

public struct NextRunInfo: Codable, Sendable, Equatable {
    public var epoch: Double
    public var weekMinute: Int
    public var hhmm: String
    public var weekday: Int
    public var dayLabel: String
    public var main: String
    public var sub: String
    public var text: String
    public var lands: String
    public var held: Bool
    public var note: String

    enum CodingKeys: String, CodingKey {
        case epoch
        case weekMinute = "week_minute"
        case hhmm, weekday
        case dayLabel = "day_label"
        case main, sub, text, lands, held, note
    }

    public init(main: String = "", sub: String = "", text: String = "", lands: String = "", hhmm: String = "", weekday: Int = 0, dayLabel: String = "", epoch: Double = 0, weekMinute: Int = 0, held: Bool = false, note: String = "") {
        self.epoch = epoch
        self.weekMinute = weekMinute
        self.hhmm = hhmm
        self.weekday = weekday
        self.dayLabel = dayLabel
        self.main = main
        self.sub = sub
        self.text = text
        self.lands = lands
        self.held = held
        self.note = note
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.epoch = (try? c.decodeIfPresent(Double.self, forKey: .epoch)) ?? 0
        self.weekMinute = (try? c.decodeIfPresent(Int.self, forKey: .weekMinute)) ?? 0
        self.hhmm = (try? c.decodeIfPresent(String.self, forKey: .hhmm)) ?? ""
        self.weekday = (try? c.decodeIfPresent(Int.self, forKey: .weekday)) ?? 0
        self.dayLabel = (try? c.decodeIfPresent(String.self, forKey: .dayLabel)) ?? ""
        self.main = (try? c.decodeIfPresent(String.self, forKey: .main)) ?? ""
        self.sub = (try? c.decodeIfPresent(String.self, forKey: .sub)) ?? ""
        self.text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        self.lands = (try? c.decodeIfPresent(String.self, forKey: .lands)) ?? ""
        self.held = (try? c.decodeIfPresent(Bool.self, forKey: .held)) ?? false
        self.note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
    }
}

public struct LineupSummary: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var displayId: String
    public var kind: String
    public var badge: String
    public var modeLabel: String
    public var enabled: Bool
    public var status: String
    public var statusLabel: String
    public var statusReason: String
    public var statusTitle: String
    public var holding: Bool
    public var days: [Bool]
    public var daysLabel: String
    public var daysText: String
    public var window: LineupWindowView?
    public var stepCount: Int
    public var stepMinutes: Int?
    public var stepLabel: String
    public var cycleMinutes: Int
    public var cycleLabel: String
    public var refreshesToday: Int
    public var nextRun: NextRunInfo?
    public var steps: [StepSummary]
    public var warnings: [String]
    public var priorityMode: Bool
    public var missingCount: Int

    enum CodingKeys: String, CodingKey {
        case id, name
        case displayId = "display_id"
        case kind, badge
        case modeLabel = "mode_label"
        case enabled, status
        case statusLabel = "status_label"
        case statusReason = "status_reason"
        case statusTitle = "status_title"
        case holding, days
        case daysLabel = "days_label"
        case daysText = "days_text"
        case window
        case stepCount = "step_count"
        case stepMinutes = "step_minutes"
        case stepLabel = "step_label"
        case cycleMinutes = "cycle_minutes"
        case cycleLabel = "cycle_label"
        case refreshesToday = "refreshes_today"
        case nextRun = "next_run"
        case steps, warnings
        case priorityMode = "priority_mode"
        case missingCount = "missing_count"
    }

    public init(
        id: String,
        name: String,
        displayId: String = "",
        kind: String = "cycle",
        badge: String = "Rotation",
        modeLabel: String = "Rotation",
        enabled: Bool = true,
        status: String = "live",
        statusLabel: String = "Live",
        statusReason: String = "",
        statusTitle: String = "",
        holding: Bool = false,
        days: [Bool] = Array(repeating: true, count: 7),
        daysLabel: String = "Every day",
        daysText: String = "every day",
        window: LineupWindowView? = nil,
        stepCount: Int = 0,
        stepMinutes: Int? = nil,
        stepLabel: String = "",
        cycleMinutes: Int = 0,
        cycleLabel: String = "",
        refreshesToday: Int = 0,
        nextRun: NextRunInfo? = nil,
        steps: [StepSummary] = [],
        warnings: [String] = [],
        priorityMode: Bool = false,
        missingCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.displayId = displayId
        self.kind = kind
        self.badge = badge
        self.modeLabel = modeLabel
        self.enabled = enabled
        self.status = status
        self.statusLabel = statusLabel
        self.statusReason = statusReason
        self.statusTitle = statusTitle
        self.holding = holding
        self.days = days
        self.daysLabel = daysLabel
        self.daysText = daysText
        self.window = window
        self.stepCount = stepCount
        self.stepMinutes = stepMinutes
        self.stepLabel = stepLabel
        self.cycleMinutes = cycleMinutes
        self.cycleLabel = cycleLabel
        self.refreshesToday = refreshesToday
        self.nextRun = nextRun
        self.steps = steps
        self.warnings = warnings
        self.priorityMode = priorityMode
        self.missingCount = missingCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? id
        self.displayId = try c.decodeIfPresent(String.self, forKey: .displayId) ?? ""
        self.kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "cycle"
        self.badge = try c.decodeIfPresent(String.self, forKey: .badge) ?? "Rotation"
        self.modeLabel = try c.decodeIfPresent(String.self, forKey: .modeLabel) ?? badge
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? "off"
        self.statusLabel = try c.decodeIfPresent(String.self, forKey: .statusLabel) ?? ""
        self.statusReason = try c.decodeIfPresent(String.self, forKey: .statusReason) ?? ""
        self.statusTitle = try c.decodeIfPresent(String.self, forKey: .statusTitle) ?? ""
        self.holding = try c.decodeIfPresent(Bool.self, forKey: .holding) ?? false
        self.days = try c.decodeIfPresent([Bool].self, forKey: .days) ?? Array(repeating: true, count: 7)
        self.daysLabel = try c.decodeIfPresent(String.self, forKey: .daysLabel) ?? "Every day"
        self.daysText = try c.decodeIfPresent(String.self, forKey: .daysText) ?? "every day"
        self.window = try c.decodeIfPresent(LineupWindowView.self, forKey: .window)
        self.stepCount = try c.decodeIfPresent(Int.self, forKey: .stepCount) ?? 0
        self.stepMinutes = try c.decodeIfPresent(Int.self, forKey: .stepMinutes)
        self.stepLabel = try c.decodeIfPresent(String.self, forKey: .stepLabel) ?? ""
        self.cycleMinutes = try c.decodeIfPresent(Int.self, forKey: .cycleMinutes) ?? 0
        self.cycleLabel = try c.decodeIfPresent(String.self, forKey: .cycleLabel) ?? ""
        self.refreshesToday = try c.decodeIfPresent(Int.self, forKey: .refreshesToday) ?? 0
        self.nextRun = try c.decodeIfPresent(NextRunInfo.self, forKey: .nextRun)
        self.steps = try c.decodeIfPresent([StepSummary].self, forKey: .steps) ?? []
        self.warnings = try c.decodeIfPresent([String].self, forKey: .warnings) ?? []
        self.priorityMode = try c.decodeIfPresent(Bool.self, forKey: .priorityMode) ?? false
        self.missingCount = try c.decodeIfPresent(Int.self, forKey: .missingCount) ?? 0
    }
}

// MARK: - Conditions (matches app/state/conditions.py verbatim)

public enum ConditionKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case haEntity = "ha_entity"
    case timeWindow = "time_window"
    case sun = "sun"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .haEntity: "Home Assistant Entity"
        case .timeWindow: "Time Window"
        case .sun: "Sun Position"
        }
    }
}

public enum HAOperator: String, Codable, Sendable, CaseIterable, Identifiable {
    case equals = "=="
    case notEquals = "!="
    case greater = ">"
    case less = "<"
    case greaterOrEqual = ">="
    case lessOrEqual = "<="
    case inSet = "in"
    case presentWithinSeconds = "present_within_seconds"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .equals: "equals"
        case .notEquals: "does not equal"
        case .greater: "greater than"
        case .less: "less than"
        case .greaterOrEqual: "at least"
        case .lessOrEqual: "at most"
        case .inSet: "is one of"
        case .presentWithinSeconds: "changed within (sec)"
        }
    }

    public var isNumeric: Bool {
        switch self {
        case .greater, .less, .greaterOrEqual, .lessOrEqual, .presentWithinSeconds: true
        default: false
        }
    }
}

public enum SunOperator: String, Codable, Sendable, CaseIterable, Identifiable {
    case beforeSunrise = "before_sunrise"
    case afterSunset = "after_sunset"
    case isDay = "is_day"
    case isNight = "is_night"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .beforeSunrise: "Before sunrise"
        case .afterSunset: "After sunset"
        case .isDay: "During daytime"
        case .isNight: "During nighttime"
        }
    }
}

public struct LineupCondition: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var sourceKind: ConditionKind
    public var sourceId: String
    public var operatorName: String
    public var ifUnknown: String // "pass" | "fail"
    // Typed payload mirrors app/state/conditions.py value shapes
    public var textValue: String
    public var listValues: [String]
    public var numberValue: Double
    public var startLocal: String
    public var endLocal: String
    public var daysOfWeek: [Int]
    public var offsetMinutes: Int

    public init(
        id: UUID = UUID(),
        sourceKind: ConditionKind = .timeWindow,
        sourceId: String = "",
        operatorName: String = "in",
        ifUnknown: String = "pass",
        textValue: String = "on",
        listValues: [String] = [],
        numberValue: Double = 0,
        startLocal: String = "08:00",
        endLocal: String = "22:00",
        daysOfWeek: [Int] = [],
        offsetMinutes: Int = 0
    ) {
        self.id = id
        self.sourceKind = sourceKind
        self.sourceId = sourceId
        self.operatorName = operatorName
        self.ifUnknown = ifUnknown
        self.textValue = textValue
        self.listValues = listValues
        self.numberValue = numberValue
        self.startLocal = startLocal
        self.endLocal = endLocal
        self.daysOfWeek = daysOfWeek
        self.offsetMinutes = offsetMinutes
    }

    public static func timeWindow(start: String = "08:00", end: String = "22:00", days: [Int] = []) -> LineupCondition {
        LineupCondition(
            sourceKind: .timeWindow,
            sourceId: "",
            operatorName: "in",
            startLocal: start,
            endLocal: end,
            daysOfWeek: days
        )
    }

    public static func sun(_ op: SunOperator = .isDay, offsetMinutes: Int = 0) -> LineupCondition {
        LineupCondition(
            sourceKind: .sun,
            sourceId: "",
            operatorName: op.rawValue,
            offsetMinutes: offsetMinutes
        )
    }

    public static func haEntity(_ entityId: String = "", op: HAOperator = .equals, value: String = "on", ifUnknown: String = "pass") -> LineupCondition {
        LineupCondition(
            sourceKind: .haEntity,
            sourceId: entityId,
            operatorName: op.rawValue,
            ifUnknown: ifUnknown,
            textValue: value
        )
    }

    /// Encode to Tesserae's exact backend JSON shape (app/state/conditions.py).
    public func toTesseraeJSON() -> [String: Any] {
        var obj: [String: Any] = [
            "source_kind": sourceKind.rawValue,
            "source_id": sourceKind == .haEntity ? sourceId.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            "operator": operatorName,
            "if_unknown": ifUnknown == "fail" ? "fail" : "pass"
        ]
        switch sourceKind {
        case .haEntity:
            if operatorName == "in" {
                let items = listValues.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                obj["value"] = items.isEmpty
                    ? textValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    : items
            } else if HAOperator(rawValue: operatorName)?.isNumeric == true {
                obj["value"] = numberValue
            } else {
                obj["value"] = textValue
            }
        case .timeWindow:
            obj["operator"] = "in"
            obj["value"] = [
                "start_local": startLocal,
                "end_local": endLocal,
                "days_of_week": daysOfWeek.sorted()
            ]
        case .sun:
            obj["value"] = ["offset_minutes": max(-720, min(720, offsetMinutes))]
        }
        return obj
    }

    /// Parse from Tesserae's JSON object.
    public static func fromTesseraeJSON(_ dict: [String: Any]) -> LineupCondition? {
        guard let kindRaw = dict["source_kind"] as? String,
              let kind = ConditionKind(rawValue: kindRaw),
              let op = dict["operator"] as? String else {
            return nil
        }
        let sourceId = (dict["source_id"] as? String) ?? ""
        let ifUnknown = (dict["if_unknown"] as? String) ?? "pass"
        var cond = LineupCondition(
            sourceKind: kind,
            sourceId: sourceId,
            operatorName: op,
            ifUnknown: ifUnknown
        )
        switch kind {
        case .haEntity:
            if let arr = dict["value"] as? [Any] {
                let strs = arr.map { "\($0)" }
                cond.listValues = strs
                cond.textValue = strs.joined(separator: ", ")
            } else if let n = dict["value"] as? NSNumber {
                if CFGetTypeID(n) == CFBooleanGetTypeID() {
                    cond.textValue = n.boolValue ? "true" : "false"
                } else {
                    cond.numberValue = n.doubleValue
                    cond.textValue = formatNumber(n.doubleValue)
                }
            } else if let s = dict["value"] as? String {
                cond.textValue = s
                if let d = Double(s) { cond.numberValue = d }
            }
        case .timeWindow:
            if let v = dict["value"] as? [String: Any] {
                cond.startLocal = (v["start_local"] as? String) ?? "08:00"
                cond.endLocal = (v["end_local"] as? String) ?? "22:00"
                if let dows = v["days_of_week"] as? [Any] {
                    cond.daysOfWeek = dows.compactMap { $0 as? Int }.filter { (0...6).contains($0) }.sorted()
                }
            }
        case .sun:
            if let v = dict["value"] as? [String: Any], let off = v["offset_minutes"] as? Int {
                cond.offsetMinutes = off
            }
        }
        return cond
    }

    /// Ignore UUID for semantic equality checks in staging diff.
    public func semanticallyEquals(_ other: LineupCondition) -> Bool {
        guard sourceKind == other.sourceKind,
              sourceId.trimmingCharacters(in: .whitespaces) == other.sourceId.trimmingCharacters(in: .whitespaces),
              operatorName == other.operatorName,
              ifUnknown == other.ifUnknown else {
            return false
        }
        switch sourceKind {
        case .haEntity:
            if operatorName == "in" {
                return normalizedList == other.normalizedList
            } else if HAOperator(rawValue: operatorName)?.isNumeric == true {
                return numberValue == other.numberValue
            }
            return textValue == other.textValue
        case .timeWindow:
            return startLocal == other.startLocal && endLocal == other.endLocal && daysOfWeek.sorted() == other.daysOfWeek.sorted()
        case .sun:
            return offsetMinutes == other.offsetMinutes
        }
    }

    private var normalizedList: [String] {
        let base = listValues.isEmpty
            ? textValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            : listValues.map { $0.trimmingCharacters(in: .whitespaces) }
        return base.filter { !$0.isEmpty }.sorted()
    }

    public var summaryLabel: String {
        switch sourceKind {
        case .haEntity:
            let entity = sourceId.isEmpty ? "entity" : sourceId
            let opLabel = HAOperator(rawValue: operatorName)?.displayName ?? operatorName
            let val: String
            if operatorName == "in" {
                val = "[\(normalizedList.joined(separator: ", "))]"
            } else if operatorName == "present_within_seconds" {
                val = "\(Int(numberValue))s"
            } else if HAOperator(rawValue: operatorName)?.isNumeric == true {
                val = Self.formatNumber(numberValue)
            } else {
                val = textValue
            }
            return "\(entity) \(opLabel) \(val)"
        case .timeWindow:
            let dayPart = daysOfWeek.isEmpty ? "" : " · \(TimelineMath.formatDays(daysOfWeek))"
            return "\(startLocal)–\(endLocal)\(dayPart)"
        case .sun:
            let opLabel = SunOperator(rawValue: operatorName)?.displayName ?? operatorName
            if offsetMinutes == 0 { return opLabel }
            let sign = offsetMinutes > 0 ? "+" : ""
            return "\(opLabel) (\(sign)\(offsetMinutes)m)"
        }
    }

    private static func formatNumber(_ d: Double) -> String {
        d.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(d)) : String(d)
    }

    // Custom Codable so JSON presets remain readable & stable
    enum CodingKeys: String, CodingKey {
        case id, sourceKind, sourceId, operatorName, ifUnknown, textValue, listValues, numberValue, startLocal, endLocal, daysOfWeek, offsetMinutes
    }
}

public struct ConditionEvaluationItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(sourceKind)-\(sourceId)-\(operatorName)-\(observed)" }
    public var passed: Bool
    public var observed: String
    public var reason: String
    public var sourceKind: String
    public var sourceId: String
    public var operatorName: String

    enum CodingKeys: String, CodingKey {
        case passed, observed, reason
        case sourceKind = "source_kind"
        case sourceId = "source_id"
        case operatorName = "operator"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.passed = try c.decodeIfPresent(Bool.self, forKey: .passed) ?? false
        self.observed = try c.decodeIfPresent(String.self, forKey: .observed) ?? ""
        self.reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? ""
        self.sourceKind = try c.decodeIfPresent(String.self, forKey: .sourceKind) ?? ""
        self.sourceId = try c.decodeIfPresent(String.self, forKey: .sourceId) ?? ""
        self.operatorName = try c.decodeIfPresent(String.self, forKey: .operatorName) ?? ""
    }
}

public struct ConditionTestResponse: Codable, Sendable, Equatable {
    public var allPassed: Bool
    public var results: [ConditionEvaluationItem]

    enum CodingKeys: String, CodingKey {
        case allPassed = "all_passed"
        case results
    }
}

public struct HAEntityOption: Codable, Sendable, Equatable, Identifiable {
    public var id: String { value }
    public var value: String
    public var label: String
    public var friendly: String
    public var domain: String
    public var state: String

    public init(value: String, label: String, friendly: String = "", domain: String = "", state: String = "") {
        self.value = value
        self.label = label
        self.friendly = friendly
        self.domain = domain
        self.state = state
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.value = try c.decode(String.self, forKey: .value)
        self.label = try c.decodeIfPresent(String.self, forKey: .label) ?? value
        self.friendly = try c.decodeIfPresent(String.self, forKey: .friendly) ?? ""
        self.domain = try c.decodeIfPresent(String.self, forKey: .domain) ?? ""
        self.state = try c.decodeIfPresent(String.self, forKey: .state) ?? ""
    }
}

// MARK: - Editable Lineup (Staged Editing & Deploy Model)

public enum WhenMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case at = "at"
    case between = "between"
    case manual = "manual"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .at: "At a time"
        case .between: "Between hours"
        case .manual: "By hand"
        }
    }
}

public enum AdvanceMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case scheduled = "scheduled"
    case priority = "priority"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .scheduled: "Scheduled cycle"
        case .priority: "Priority rules"
        }
    }
}

public struct EditableStep: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var pageId: String
    public var dwellMinutes: Int? // nil = inherit deck interval
    /// Matches editor_state override: nil (inherit), "request", or numeric minutes string ("0", "15", ...)
    public var refreshOverride: String?
    public var conditions: [LineupCondition]

    public init(
        id: UUID = UUID(),
        pageId: String,
        dwellMinutes: Int? = nil,
        refreshOverride: String? = nil,
        conditions: [LineupCondition] = []
    ) {
        self.id = id
        self.pageId = pageId
        self.dwellMinutes = dwellMinutes
        self.refreshOverride = refreshOverride
        self.conditions = conditions
    }

    public func effectiveDwell(defaultInterval: Int) -> Int {
        dwellMinutes ?? max(1, defaultInterval)
    }

    public func semanticallyEquals(_ other: EditableStep) -> Bool {
        guard pageId == other.pageId,
              dwellMinutes == other.dwellMinutes,
              (refreshOverride ?? "") == (other.refreshOverride ?? ""),
              conditions.count == other.conditions.count else {
            return false
        }
        return zip(conditions, other.conditions).allSatisfy { $0.semanticallyEquals($1) }
    }
}

public struct EditableLineup: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var isNew: Bool
    public var revision: String
    public var name: String
    public var enabled: Bool
    public var deviceIds: [String]
    public var whenMode: WhenMode
    public var startTime: String // HH:MM
    public var endTime: String   // HH:MM or 24:00 or ""
    public var daysOfWeek: [Int] // 0=Mon..6=Sun
    public var advance: String   // "manual" | "timer" | "both"
    public var intervalMinutes: Int
    public var homePageId: String
    public var entryPageId: String
    public var homeTimeoutMinutes: Int
    public var smartSync: Bool
    public var smartSyncLeadS: Int
    public var priority: Int
    public var advanceMode: AdvanceMode
    public var minHoldMinutes: Int
    public var readyCadence: String // "request" or minutes string e.g. "15"
    public var fallbackPageId: String // optional MCP-backed field
    public var steps: [EditableStep]
    public var kindHint: String // "cycle" | "interval" | "daily" | "manual"

    public init(
        id: String,
        isNew: Bool = false,
        revision: String = "",
        name: String,
        enabled: Bool = true,
        deviceIds: [String] = [],
        whenMode: WhenMode = .between,
        startTime: String = "00:00",
        endTime: String = "24:00",
        daysOfWeek: [Int] = Array(0...6),
        advance: String = "timer",
        intervalMinutes: Int = 15,
        homePageId: String = "",
        entryPageId: String = "",
        homeTimeoutMinutes: Int = 0,
        smartSync: Bool = false,
        smartSyncLeadS: Int = 10,
        priority: Int = 0,
        advanceMode: AdvanceMode = .scheduled,
        minHoldMinutes: Int = 5,
        readyCadence: String = "15",
        fallbackPageId: String = "",
        steps: [EditableStep] = [],
        kindHint: String = "cycle"
    ) {
        self.id = id
        self.isNew = isNew
        self.revision = revision
        self.name = name
        self.enabled = enabled
        self.deviceIds = deviceIds
        self.whenMode = whenMode
        self.startTime = startTime
        self.endTime = endTime
        self.daysOfWeek = daysOfWeek
        self.advance = advance
        self.intervalMinutes = intervalMinutes
        self.homePageId = homePageId
        self.entryPageId = entryPageId
        self.homeTimeoutMinutes = homeTimeoutMinutes
        self.smartSync = smartSync
        self.smartSyncLeadS = smartSyncLeadS
        self.priority = priority
        self.advanceMode = advanceMode
        self.minHoldMinutes = minHoldMinutes
        self.readyCadence = readyCadence
        self.fallbackPageId = fallbackPageId
        self.steps = steps
        self.kindHint = kindHint
    }

    public var resolvedKind: String {
        switch whenMode {
        case .manual: "manual"
        case .at: "daily"
        case .between: steps.count > 1 ? "cycle" : "interval"
        }
    }

    public var kindDisplayName: String {
        switch resolvedKind {
        case "daily": "Daily Push"
        case "interval": "Interval"
        case "manual": "Touch Deck"
        default: "Rotation"
        }
    }

    public var totalCycleMinutes: Int {
        steps.reduce(0) { $0 + $1.effectiveDwell(defaultInterval: intervalMinutes) }
    }

    public var totalConditionCount: Int {
        steps.reduce(0) { $0 + $1.conditions.count }
    }

    public var tapsFlip: Bool {
        get { advance == "both" }
        set {
            if whenMode == .manual {
                advance = "manual"
            } else {
                advance = newValue ? "both" : "timer"
            }
        }
    }

    public func semanticallyEquals(_ other: EditableLineup) -> Bool {
        guard id == other.id,
              name == other.name,
              enabled == other.enabled,
              deviceIds == other.deviceIds,
              whenMode == other.whenMode,
              startTime == other.startTime,
              endTime == other.endTime,
              daysOfWeek.sorted() == other.daysOfWeek.sorted(),
              advance == other.advance,
              intervalMinutes == other.intervalMinutes,
              homePageId == other.homePageId,
              entryPageId == other.entryPageId,
              homeTimeoutMinutes == other.homeTimeoutMinutes,
              smartSync == other.smartSync,
              smartSyncLeadS == other.smartSyncLeadS,
              priority == other.priority,
              advanceMode == other.advanceMode,
              minHoldMinutes == other.minHoldMinutes,
              readyCadence == other.readyCadence,
              fallbackPageId == other.fallbackPageId,
              steps.count == other.steps.count else {
            return false
        }
        return zip(steps, other.steps).allSatisfy { $0.semanticallyEquals($1) }
    }
}

// MARK: - Dashboards, Battery, Hardware, Events

public struct DashboardSummary: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var width: Int
    public var height: Int
    public var thumbUrl: String
    public var deviceIds: [String]
    public var subtitle: String
    public var refreshMinutes: Int
    public var missing: Bool

    public init(
        id: String,
        name: String,
        width: Int = 800,
        height: Int = 480,
        thumbUrl: String = "",
        deviceIds: [String] = [],
        subtitle: String = "",
        refreshMinutes: Int = 0,
        missing: Bool = false
    ) {
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        self.thumbUrl = thumbUrl
        self.deviceIds = deviceIds
        self.subtitle = subtitle
        self.refreshMinutes = refreshMinutes
        self.missing = missing
    }

    public var isPortrait: Bool { height > width }
    public var aspectRatio: Double {
        guard width > 0, height > 0 else { return 1.6 }
        return Double(width) / Double(height)
    }
}

public struct BatteryPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: Int64 { tMs }
    public var tMs: Int64
    public var pct: Double?
    public var mv: Int?

    enum CodingKeys: String, CodingKey {
        case tMs = "t_ms"
        case pct, mv
    }

    public var date: Date { Date(timeIntervalSince1970: Double(tMs) / 1000.0) }
}

public enum BatteryWindow: Int, CaseIterable, Identifiable, Codable, Sendable {
    case hours24 = 24
    case days3 = 72
    case days7 = 168
    case days14 = 336
    case days30 = 720

    public var id: Int { rawValue }
    public var label: String {
        switch self {
        case .hours24: "24h"
        case .days3: "3d"
        case .days7: "7d"
        case .days14: "14d"
        case .days30: "30d"
        }
    }
    public var daysApprox: Int { max(1, rawValue / 24) }
}

public struct BatteryPrediction: Codable, Sendable, Equatable {
    public var daysRemaining: Double?
    public var daysTo20Pct: Double?
    public var pctPerDay: Double?
    public var isCharging: Bool
    public var confidence: String?
    public var note: String?

    enum CodingKeys: String, CodingKey {
        case daysRemaining = "days_remaining"
        case daysToEmpty = "days_to_empty"
        case daysTo20Pct = "days_to_20pct"
        case pctPerDay = "pct_per_day"
        case slopePerDay = "slope_per_day"
        case isCharging = "is_charging"
        case confidence, note
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.daysRemaining = (try? c.decodeIfPresent(Double.self, forKey: .daysToEmpty))
            ?? (try? c.decodeIfPresent(Double.self, forKey: .daysRemaining))
        self.daysTo20Pct = try? c.decodeIfPresent(Double.self, forKey: .daysTo20Pct)
        self.pctPerDay = (try? c.decodeIfPresent(Double.self, forKey: .slopePerDay))
            ?? (try? c.decodeIfPresent(Double.self, forKey: .pctPerDay))
        self.isCharging = (try? c.decodeIfPresent(Bool.self, forKey: .isCharging)) ?? false
        self.confidence = try? c.decodeIfPresent(String.self, forKey: .confidence)
        self.note = try? c.decodeIfPresent(String.self, forKey: .note)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(daysRemaining, forKey: .daysToEmpty)
        try c.encodeIfPresent(daysTo20Pct, forKey: .daysTo20Pct)
        try c.encodeIfPresent(pctPerDay, forKey: .slopePerDay)
        try c.encode(isCharging, forKey: .isCharging)
        try c.encodeIfPresent(confidence, forKey: .confidence)
        try c.encodeIfPresent(note, forKey: .note)
    }
}

public struct BatterySeriesResponse: Codable, Sendable, Equatable {
    public var deviceId: String
    public var windowDays: Int
    public var series: [BatteryPoint]
    public var prediction: BatteryPrediction?

    enum CodingKeys: String, CodingKey {
        case deviceId = "device_id"
        case windowDays = "window_days"
        case series, prediction
    }

    public init(deviceId: String, windowDays: Int, series: [BatteryPoint], prediction: BatteryPrediction? = nil) {
        self.deviceId = deviceId
        self.windowDays = windowDays
        self.series = series
        self.prediction = prediction
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.deviceId = (try? c.decodeIfPresent(String.self, forKey: .deviceId)) ?? ""
        self.windowDays = (try? c.decodeIfPresent(Int.self, forKey: .windowDays)) ?? 7
        self.series = (try? c.decodeIfPresent([BatteryPoint].self, forKey: .series)) ?? []
        self.prediction = try? c.decodeIfPresent(BatteryPrediction.self, forKey: .prediction)
    }

    public var latestPercent: Double? { series.last(where: { $0.pct != nil })?.pct }
    public var latestMillivolts: Int? { series.last(where: { $0.mv != nil })?.mv }
}

public struct DeviceOverlayInfo: Codable, Sendable, Equatable {
    public var schema: Int
    public var maxTargets: Int

    enum CodingKeys: String, CodingKey {
        case schema
        case maxTargets = "max_targets"
    }
}

public struct DeviceProtoInfo: Codable, Sendable, Equatable {
    public var v: Int
}

public struct DeviceDeckCacheInfo: Codable, Sendable, Equatable {
    public var capacityBytes: Int

    enum CodingKeys: String, CodingKey {
        case capacityBytes = "capacity_bytes"
    }
}

public struct DeviceHardwareInfo: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var kind: String
    public var w: Int?
    public var h: Int?
    public var colorMode: String?
    public var colors: [String]
    public var gamut: String?
    public var mono: Bool
    public var touch: Bool
    public var firmwareVersion: String?
    public var overlay: DeviceOverlayInfo?
    public var proto: DeviceProtoInfo?
    public var deckCache: DeviceDeckCacheInfo?

    enum CodingKeys: String, CodingKey {
        case id, name, kind, w, h
        case colorMode = "color_mode"
        case colors, gamut, mono, touch
        case firmwareVersion = "firmware_version"
        case overlay, proto
        case deckCache = "deck_cache"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? id
        self.kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? ""
        self.w = try c.decodeIfPresent(Int.self, forKey: .w)
        self.h = try c.decodeIfPresent(Int.self, forKey: .h)
        self.colorMode = try c.decodeIfPresent(String.self, forKey: .colorMode)
        self.colors = try c.decodeIfPresent([String].self, forKey: .colors) ?? []
        self.gamut = try c.decodeIfPresent(String.self, forKey: .gamut)
        self.mono = try c.decodeIfPresent(Bool.self, forKey: .mono) ?? false
        self.touch = try c.decodeIfPresent(Bool.self, forKey: .touch) ?? false
        self.firmwareVersion = try c.decodeIfPresent(String.self, forKey: .firmwareVersion)
        self.overlay = try c.decodeIfPresent(DeviceOverlayInfo.self, forKey: .overlay)
        self.proto = try c.decodeIfPresent(DeviceProtoInfo.self, forKey: .proto)
        self.deckCache = try c.decodeIfPresent(DeviceDeckCacheInfo.self, forKey: .deckCache)
    }
}

public struct ServerEvent: Codable, Sendable, Equatable, Identifiable {
    public var id: Int
    public var type: String
    public var timestamp: Double
    public var source: String
    public var target: String
    public var status: String
    public var error: String?
    public var durationS: Double?
    public var extraSummary: String
    public var rawPayloadJSON: String
    public var conditionNotes: [String]

    enum CodingKeys: String, CodingKey {
        case id, type, timestamp, source, target, status, error
        case durationS = "duration_s"
        case extra
        case rawPayloadJSON
        case conditionNotes
    }

    public init(
        id: Int,
        type: String,
        timestamp: Double,
        source: String = "",
        target: String = "",
        status: String = "ok",
        error: String? = nil,
        durationS: Double? = nil,
        extraSummary: String = "",
        rawPayloadJSON: String = "",
        conditionNotes: [String] = []
    ) {
        self.id = id
        self.type = type
        self.timestamp = timestamp
        self.source = source
        self.target = target
        self.status = status
        self.error = error
        self.durationS = durationS
        self.extraSummary = extraSummary
        self.rawPayloadJSON = rawPayloadJSON
        self.conditionNotes = conditionNotes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(Int.self, forKey: .id) ?? Int.random(in: 1...Int.max)
        self.type = try c.decodeIfPresent(String.self, forKey: .type) ?? "event"
        self.timestamp = try c.decodeIfPresent(Double.self, forKey: .timestamp) ?? Date().timeIntervalSince1970
        self.source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        self.target = try c.decodeIfPresent(String.self, forKey: .target) ?? ""
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        self.error = try c.decodeIfPresent(String.self, forKey: .error)
        self.durationS = try c.decodeIfPresent(Double.self, forKey: .durationS)
        self.rawPayloadJSON = try c.decodeIfPresent(String.self, forKey: .rawPayloadJSON) ?? ""
        self.conditionNotes = try c.decodeIfPresent([String].self, forKey: .conditionNotes) ?? []
        if let dict = try? c.decodeIfPresent([String: AnyCodableValue].self, forKey: .extra) {
            self.extraSummary = dict
                .sorted(by: { $0.key < $1.key })
                .compactMap { k, v in
                    let s = v.description
                    return s.isEmpty ? nil : "\(k): \(s)"
                }
                .prefix(4)
                .joined(separator: " · ")
        } else {
            self.extraSummary = ""
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(type, forKey: .type)
        try c.encode(timestamp, forKey: .timestamp)
        try c.encode(source, forKey: .source)
        try c.encode(target, forKey: .target)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(error, forKey: .error)
        try c.encodeIfPresent(durationS, forKey: .durationS)
        if !rawPayloadJSON.isEmpty {
            try c.encode(rawPayloadJSON, forKey: .rawPayloadJSON)
        }
        if !conditionNotes.isEmpty {
            try c.encode(conditionNotes, forKey: .conditionNotes)
        }
    }

    public var date: Date { Date(timeIntervalSince1970: timestamp) }
}

private enum AnyCodableValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([AnyCodableValue])
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([AnyCodableValue].self) { self = .array(a) }
        else { self = .null }
    }

    var description: String {
        switch self {
        case .string(let s): s
        case .number(let n): n.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(n))" : "\(n)"
        case .bool(let b): b ? "true" : "false"
        case .array(let a): a.map(\.description).joined(separator: ", ")
        case .null: ""
        }
    }
}

// MARK: - Presets / Profiles (local snapshots)

public struct LineupPreset: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var notes: String
    public var createdAt: Date
    public var lineups: [EditableLineup]

    public init(id: UUID = UUID(), name: String, notes: String = "", createdAt: Date = Date(), lineups: [EditableLineup]) {
        self.id = id
        self.name = name
        self.notes = notes
        self.createdAt = createdAt
        self.lineups = lineups
    }
}

// MARK: - App Preferences

public enum RefreshCadence: Int, Codable, Sendable, CaseIterable, Identifiable {
    case manual = 0
    case fifteenSeconds = 15
    case thirtySeconds = 30
    case sixtySeconds = 60

    public var id: Int { rawValue }
    public var displayName: String {
        switch self {
        case .manual: "Manual only"
        case .fifteenSeconds: "Every 15 sec"
        case .thirtySeconds: "Every 30 sec"
        case .sixtySeconds: "Every 60 sec"
        }
    }
}

public enum AppearanceChoice: String, Codable, Sendable, CaseIterable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .system: "Follow System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

public struct ConnectionSettings: Codable, Sendable, Equatable {
    public var serverURL: String
    public var username: String
    public var refreshCadence: RefreshCadence
    public var liveEventsEnabled: Bool
    public var appearance: AppearanceChoice
    public var recentServerURLs: [String]

    public static let defaultURL = ""
    public static let placeholderURL = "http://tesserae.local:8765"

    enum CodingKeys: String, CodingKey {
        case serverURL, username, refreshCadence, liveEventsEnabled, appearance, recentServerURLs
    }

    public init(
        serverURL: String = Self.defaultURL,
        username: String = "tesserae",
        refreshCadence: RefreshCadence = .thirtySeconds,
        liveEventsEnabled: Bool = true,
        appearance: AppearanceChoice = .system,
        recentServerURLs: [String] = []
    ) {
        self.serverURL = Self.normalize(serverURL)
        self.username = username
        self.refreshCadence = refreshCadence
        self.liveEventsEnabled = liveEventsEnabled
        self.appearance = appearance
        self.recentServerURLs = recentServerURLs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.serverURL = Self.normalize(try c.decodeIfPresent(String.self, forKey: .serverURL) ?? Self.defaultURL)
        self.username = try c.decodeIfPresent(String.self, forKey: .username) ?? "tesserae"
        self.refreshCadence = try c.decodeIfPresent(RefreshCadence.self, forKey: .refreshCadence) ?? .thirtySeconds
        self.liveEventsEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveEventsEnabled) ?? true
        self.appearance = try c.decodeIfPresent(AppearanceChoice.self, forKey: .appearance) ?? .system
        self.recentServerURLs = try c.decodeIfPresent([String].self, forKey: .recentServerURLs) ?? []
    }

    public mutating func recordRecentServer(_ raw: String) {
        let normalized = Self.normalize(raw)
        guard !normalized.isEmpty else { return }
        var updated = recentServerURLs.filter {
            Self.normalize($0).caseInsensitiveCompare(normalized) != .orderedSame
        }
        updated.insert(normalized, at: 0)
        recentServerURLs = Array(updated.prefix(6))
    }

    public static func normalize(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        if !trimmed.isEmpty && !trimmed.contains("://") {
            trimmed = "http://" + trimmed
        }
        return trimmed
    }

    public var normalizedBaseURL: URL? {
        let norm = Self.normalize(serverURL)
        guard !norm.isEmpty else { return nil }
        return URL(string: norm)
    }

    public var isPlainHTTP: Bool {
        normalizedBaseURL?.scheme?.lowercased() == "http"
    }

    /// True when the configured host is loopback, mDNS `.local`, or an RFC1918 private LAN IPv4 address.
    public var isLocalHost: Bool {
        guard let host = normalizedBaseURL?.host?.lowercased(), !host.isEmpty else { return false }
        if host == "localhost" || host == "127.0.0.1" || host == "::1" || host.hasSuffix(".local") {
            return true
        }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else { return false }
        if octets[0] == 10 { return true }
        if octets[0] == 192 && octets[1] == 168 { return true }
        if octets[0] == 172 && (16...31).contains(octets[1]) { return true }
        return false
    }
}

public struct DeviceFirmwareStatus: Codable, Sendable, Equatable {
    public var deviceId: String
    public var deviceName: String
    public var installedVersion: String
    public var availableVersion: String
    public var status: String // "available" | "current" | "busy" | "attention" | "usb" | "unknown"
    public var searchText: String
    public var autoUpdate: Bool
    public var releaseURL: String?

    public init(
        deviceId: String = "",
        deviceName: String,
        installedVersion: String = "",
        availableVersion: String = "",
        status: String = "unknown",
        searchText: String = "",
        autoUpdate: Bool = false,
        releaseURL: String? = nil
    ) {
        self.deviceId = deviceId
        self.deviceName = deviceName
        self.installedVersion = installedVersion
        self.availableVersion = availableVersion
        self.status = status
        self.searchText = searchText
        self.autoUpdate = autoUpdate
        self.releaseURL = releaseURL
    }

    public static func formatVersion(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed.lowercased().hasPrefix("v") ? trimmed : "v\(trimmed)"
    }

    public var displayInstalled: String { Self.formatVersion(installedVersion) }
    public var displayAvailable: String { Self.formatVersion(availableVersion) }

    public var updateAvailable: Bool {
        if status == "available" { return true }
        guard !availableVersion.isEmpty else { return false }
        if installedVersion.isEmpty { return false }
        return Self.isNewerVersion(availableVersion, than: installedVersion)
    }

    public static func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"^[vV]"#, with: "", options: .regularExpression)
                .split(separator: "-").first.map(String.init) ?? s
            return clean.split(separator: ".").compactMap { Int($0) }
        }
        let a = parts(candidate)
        let b = parts(current)
        guard !a.isEmpty, !b.isEmpty else { return candidate != current }
        for i in 0..<max(a.count, b.count) {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    public var matchesId: (String) -> Bool {
        let tokens = Set(searchText.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init))
        let explicit = deviceId.lowercased()
        let name = deviceName.lowercased()
        return { id in
            let target = id.lowercased()
            return (!explicit.isEmpty && explicit == target) || tokens.contains(target) || (!name.isEmpty && name == target)
        }
    }
}

public enum HeartbeatHealth: String, Sendable, Equatable {
    case ok
    case stale
    case offline
}

public struct HeartbeatStatus: Sendable, Equatable {
    public let health: HeartbeatHealth
    public let lastSeen: Date?
    public let ageShort: String?
    public let expectedMinutes: Int?
    public let summary: String
    public let detail: String

    public var isWarning: Bool { health != .ok }

    public static func formatAge(_ seconds: TimeInterval) -> String {
        let totalMins = max(0, Int(seconds / 60))
        if totalMins < 1 { return "just now" }
        if totalMins < 60 { return "\(totalMins)m" }
        let hours = totalMins / 60
        let mins = totalMins % 60
        if hours < 24 {
            return mins > 0 ? "\(hours)h \(mins)m" : "\(hours)h"
        }
        let days = hours / 24
        let remHours = hours % 24
        return remHours > 0 ? "\(days)d \(remHours)h" : "\(days)d"
    }

    public static func evaluate(
        display: DisplayView,
        lastTelemetryDate: Date?,
        now: Date = Date()
    ) -> HeartbeatStatus {
        let expectedMin = display.link.checkinMinutes
        let lowerLabel = display.link.label.lowercased()
        let thresholdS = max(Double(expectedMin ?? 15) * 60.0 * 3.0, 2700.0) // >= 3 wake cycles, min 45m
        let cadenceNote = expectedMin.map { "Expected every \($0) min." } ?? "Check-in interval unknown."

        if let last = lastTelemetryDate {
            let ageS = max(0, now.timeIntervalSince(last))
            let ageStr = formatAge(ageS)
            if lowerLabel == "offline" || display.link.mode == "unknown" {
                return HeartbeatStatus(
                    health: .offline,
                    lastSeen: last,
                    ageShort: ageStr,
                    expectedMinutes: expectedMin,
                    summary: "Offline · \(ageStr)",
                    detail: "Last heartbeat \(ageStr) ago. \(cadenceNote)"
                )
            }
            if ageS > thresholdS {
                return HeartbeatStatus(
                    health: .stale,
                    lastSeen: last,
                    ageShort: ageStr,
                    expectedMinutes: expectedMin,
                    summary: "No heartbeat · \(ageStr)",
                    detail: "Last heartbeat \(ageStr) ago. \(cadenceNote) Check power, battery, or Wi-Fi."
                )
            }
            let summary = ageStr == "just now" ? "Heartbeat just now" : "Heartbeat \(ageStr) ago"
            return HeartbeatStatus(
                health: .ok,
                lastSeen: last,
                ageShort: ageStr,
                expectedMinutes: expectedMin,
                summary: summary,
                detail: "\(summary). \(cadenceNote)"
            )
        }

        // No telemetry sample loaded yet — fall back strictly to Tesserae's own link status signals.
        if lowerLabel == "offline" || (display.link.mode == "unknown" && !display.link.live && !display.link.connected) {
            return HeartbeatStatus(
                health: .offline,
                lastSeen: nil,
                ageShort: nil,
                expectedMinutes: expectedMin,
                summary: "No heartbeat",
                detail: "Tesserae has not heard from this display recently. \(cadenceNote)"
            )
        }
        if lowerLabel.hasPrefix("checked in ") && (lowerLabel.contains("h ago") || lowerLabel.contains("d ago")) {
            return HeartbeatStatus(
                health: .stale,
                lastSeen: nil,
                ageShort: nil,
                expectedMinutes: expectedMin,
                summary: display.link.label,
                detail: display.link.title.isEmpty ? "Contact looks stale. \(cadenceNote)" : display.link.title
            )
        }
        if display.link.mode == "sleeps" && lowerLabel == "sleeps" {
            return HeartbeatStatus(
                health: .stale,
                lastSeen: nil,
                ageShort: nil,
                expectedMinutes: expectedMin,
                summary: "No wake scheduled",
                detail: "Next check-in is unknown. \(cadenceNote)"
            )
        }
        return HeartbeatStatus(
            health: .ok,
            lastSeen: nil,
            ageShort: nil,
            expectedMinutes: expectedMin,
            summary: display.link.label.isEmpty ? "Healthy" : display.link.label,
            detail: display.link.title
        )
    }
}

public enum SyncStateKind: String, Sendable, Equatable {
    case inSync
    case queued
    case manualOverride
    case held
}

public struct DisplaySyncStatus: Sendable, Equatable {
    public let kind: SyncStateKind
    public let badgeLabel: String
    public let shortBadgeLabel: String
    public let headline: String
    public let detail: String
    public let targetLineupId: String?
    public let targetLineupName: String?
    public let resumesAtLabel: String?
    public let canResumeNow: Bool

    public var isActionable: Bool { kind != .inSync }

    public static func evaluate(
        display: DisplayView,
        activeLineups: [EditableLineup]
    ) -> DisplaySyncStatus {
        let nextAt = display.nextUpdate?.atLabel.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resumesAt = nextAt.isEmpty ? nil : nextAt
        let nextIn = display.nextUpdate?.inLabel.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let inSuffix = nextIn.isEmpty ? "" : " (\(nextIn))"

        // Pick the lineup that should regain control on Resume:
        // 1. nextUpdate.lineupId  2. scheduled.lineupId  3. first enabled non-manual lineup in activeLineups or view.json
        func resolveLineup(id: String?) -> (id: String, name: String)? {
            guard let id, !id.isEmpty else { return nil }
            if let draft = activeLineups.first(where: { $0.id == id && !$0.isNew }) {
                return (draft.id, draft.name)
            }
            if let summary = display.lineups.first(where: { $0.id == id }) {
                return (summary.id, summary.name)
            }
            return nil
        }

        let target: (id: String, name: String)? =
            resolveLineup(id: display.nextUpdate?.lineupId)
            ?? resolveLineup(id: display.scheduled?.lineupId)
            ?? activeLineups
                .filter { $0.enabled && !$0.isNew && $0.whenMode != .manual }
                .sorted { $0.priority > $1.priority }
                .first
                .map { ($0.id, $0.name) }
            ?? display.lineups
                .first { $0.enabled && $0.kind.lowercased() != "manual" }
                .map { ($0.id, $0.name) }

        let isHeld = (display.nextUpdate?.held == true) || (display.scheduled?.holding == true)
        if isHeld {
            let badge = resumesAt.map { "Held until \($0)" } ?? "Held"
            let shortBadge = resumesAt.map { "Held · \($0)" } ?? "Held"
            let queuedSuffix = display.queued.map { q in
                q.lands.isEmpty ? " A frame is also queued for next wake." : " A frame is also queued for \(q.lands)."
            } ?? ""
            let headline = resumesAt.map { "Paused by a hold until \($0)\(inSuffix)" } ?? "Paused by a manual hold"
            let detail: String
            if let target {
                detail = "A timed hold keeps the current frame on screen\(resumesAt.map { " until \($0)" } ?? ""). Resume pushes \(target.name) back right away; Tesserae's hold timer continues in the background until it expires.\(queuedSuffix)"
            } else {
                detail = "A timed hold keeps the current frame on screen\(resumesAt.map { " until \($0)" } ?? "").\(queuedSuffix)"
            }
            return DisplaySyncStatus(
                kind: .held,
                badgeLabel: badge,
                shortBadgeLabel: shortBadge,
                headline: headline,
                detail: detail,
                targetLineupId: target?.id,
                targetLineupName: target?.name,
                resumesAtLabel: resumesAt,
                canResumeNow: target != nil
            )
        }

        if let q = display.queued {
            let lands = q.lands.trimmingCharacters(in: .whitespacesAndNewlines)
            let qName = q.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let badge = lands.isEmpty ? "Queued for wake" : "Queued · \(lands)"
            let shortBadge = lands.isEmpty ? "Queued" : "Queued \(lands)"
            let headline: String
            if !qName.isEmpty && !lands.isEmpty {
                headline = "\"\(qName)\" is queued for \(lands)"
            } else if !qName.isEmpty {
                headline = "\"\(qName)\" is queued for next wake"
            } else {
                headline = "Next frame is queued for wake"
            }
            let sentPrefix = q.sentAt.isEmpty ? "" : "Prepared at \(q.sentAt). "
            let detail = "\(sentPrefix)\(display.name) will draw it on its next wake — rotation is still active, so no action is needed."
            return DisplaySyncStatus(
                kind: .queued,
                badgeLabel: badge,
                shortBadgeLabel: shortBadge,
                headline: headline,
                detail: detail,
                targetLineupId: target?.id,
                targetLineupName: target?.name,
                resumesAtLabel: lands.isEmpty ? resumesAt : lands,
                canResumeNow: false
            )
        }

        if !display.inSync {
            let badge = resumesAt.map { "Manual · resumes \($0)" } ?? "Manual override"
            let shortBadge = resumesAt.map { "Manual · \($0)" } ?? "Manual"
            let onScreenName = display.onScreen?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let headline: String
            if !onScreenName.isEmpty, let resumesAt {
                headline = "Showing \"\(onScreenName)\" · resumes at \(resumesAt)\(inSuffix)"
            } else if let resumesAt {
                headline = "Manual override · resumes at \(resumesAt)\(inSuffix)"
            } else {
                headline = "Showing a manual override"
            }
            let detail: String
            if let target, let resumesAt {
                detail = "\(target.name) is still enabled and will take over automatically at \(resumesAt)\(inSuffix). Tap Resume Now to restore it immediately."
            } else if let target {
                detail = "\(target.name) is still enabled and will resume on its next scheduled step. Tap Resume Now to restore it immediately."
            } else {
                detail = "No enabled automatic lineup is assigned to take over next. Enable or push a lineup to start rotating again."
            }
            return DisplaySyncStatus(
                kind: .manualOverride,
                badgeLabel: badge,
                shortBadgeLabel: shortBadge,
                headline: headline,
                detail: detail,
                targetLineupId: target?.id,
                targetLineupName: target?.name,
                resumesAtLabel: resumesAt,
                canResumeNow: target != nil
            )
        }

        let summaryName = target?.name ?? display.scheduled?.lineupName ?? ""
        return DisplaySyncStatus(
            kind: .inSync,
            badgeLabel: "In sync",
            shortBadgeLabel: "In sync",
            headline: summaryName.isEmpty ? "On schedule" : "\(summaryName) is running on schedule",
            detail: resumesAt.map { "Next scheduled update at \($0)\(inSuffix)." } ?? "Showing the scheduled frame.",
            targetLineupId: target?.id,
            targetLineupName: target?.name,
            resumesAtLabel: resumesAt,
            canResumeNow: false
        )
    }
}

public enum TesseraeError: LocalizedError, Sendable {
    case invalidURL(String)
    case authRequired
    case loginFailed(String)
    case httpError(Int, String)
    case serverRefused(String)
    case bindConsentRequired(message: String, deckId: String, pageIds: [String], deviceIds: [String])
    case decodingError(String)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let s): "Invalid server URL: \(s)"
        case .authRequired: "Sign in required. Enter your Tesserae password to connect."
        case .loginFailed(let m): "Sign in failed: \(m)"
        case .httpError(let code, let body): "Server returned HTTP \(code): \(body)"
        case .serverRefused(let msg): msg
        case .bindConsentRequired(let message, _, _, _): message
        case .decodingError(let msg): "Could not parse server response: \(msg)"
        case .network(let msg): msg
        }
    }
}
