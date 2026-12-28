import Foundation

public enum DemoFixtures {
    public static let sampleEntities: [HAEntityOption] = [
        HAEntityOption(value: "binary_sensor.front_door", label: "Front Door (binary_sensor.front_door)", friendly: "Front Door", domain: "binary_sensor", state: "off"),
        HAEntityOption(value: "sun.sun", label: "Sun (sun.sun)", friendly: "Sun", domain: "sun", state: "below_horizon"),
        HAEntityOption(value: "sensor.outdoor_temperature", label: "Outdoor Temperature (sensor.outdoor_temperature)", friendly: "Outdoor Temperature", domain: "sensor", state: "6.4"),
        HAEntityOption(value: "person.alex", label: "Alex (person.alex)", friendly: "Alex", domain: "person", state: "home"),
        HAEntityOption(value: "media_player.living_room", label: "Living Room (media_player.living_room)", friendly: "Living Room", domain: "media_player", state: "paused"),
        HAEntityOption(value: "calendar.family_events", label: "Family Events (calendar.family_events)", friendly: "Family Events", domain: "calendar", state: "on")
    ]

    public static let sampleDashboards: [DashboardSummary] = [
        DashboardSummary(id: "d0000000000d", name: "Calendar", width: 800, height: 480, deviceIds: ["panel_desk"], subtitle: "Calendar & agenda", refreshMinutes: 15),
        DashboardSummary(id: "d00000000002", name: "Morning News", width: 800, height: 480, deviceIds: ["panel_desk"], subtitle: "News headlines", refreshMinutes: 15),
        DashboardSummary(id: "d00000000001", name: "Weather Almanac", width: 800, height: 480, deviceIds: ["panel_desk"], subtitle: "Local forecast", refreshMinutes: 30),
        DashboardSummary(id: "d0000000000b", name: "Server Stats", width: 800, height: 480, deviceIds: ["panel_desk"], subtitle: "Homelab health", refreshMinutes: 5),
        DashboardSummary(id: "d00000000007", name: "Flight Tracker", width: 800, height: 480, deviceIds: ["panel_desk"], subtitle: "Overhead flights", refreshMinutes: 5),
        DashboardSummary(id: "d0000000000c", name: "Family Events", width: 400, height: 300, deviceIds: ["panel_studio"], subtitle: "Upcoming events", refreshMinutes: 15),
        DashboardSummary(id: "d00000000011", name: "Weather Station", width: 400, height: 300, deviceIds: ["panel_studio"], subtitle: "Current conditions", refreshMinutes: 15),
        DashboardSummary(id: "d0000000000f", name: "Daily Summary", width: 400, height: 300, deviceIds: ["panel_studio"], subtitle: "Overview tile", refreshMinutes: 30),
        DashboardSummary(id: "d00000000004", name: "Next Tram", width: 400, height: 300, deviceIds: ["panel_office"], subtitle: "Live departures", refreshMinutes: 5),
        DashboardSummary(id: "d00000000005", name: "Home Board", width: 400, height: 300, deviceIds: ["panel_office"], subtitle: "Home status", refreshMinutes: 15),
        DashboardSummary(id: "d00000000009", name: "Rain Radar", width: 400, height: 300, deviceIds: ["panel_kitchen"], subtitle: "Live radar", refreshMinutes: 15),
        DashboardSummary(id: "d00000000010", name: "Pressure Map", width: 400, height: 300, deviceIds: ["panel_kitchen"], subtitle: "Pressure chart", refreshMinutes: 60),
        DashboardSummary(id: "d00000000008", name: "Headlines", width: 480, height: 800, deviceIds: ["panel_hallway"], subtitle: "Touch hub", refreshMinutes: 15),
        DashboardSummary(id: "d00000000003", name: "Morning Brief", width: 480, height: 800, deviceIds: ["panel_hallway"], subtitle: "Morning brief", refreshMinutes: 15),
        DashboardSummary(id: "d0000000000e", name: "Weather Poster", width: 1200, height: 1600, deviceIds: ["panel_living"], subtitle: "Spectra 6 weather", refreshMinutes: 30),
        DashboardSummary(id: "d0000000000a", name: "Photo Gallery", width: 1200, height: 1600, deviceIds: ["panel_living"], subtitle: "Family gallery", refreshMinutes: 60),
        DashboardSummary(id: "d00000000006", name: "Reading Corner", width: 1072, height: 1448, deviceIds: ["panel_bedside"], subtitle: "Grayscale reader", refreshMinutes: 30)
    ]

    public static func sampleEditableLineups() -> [String: EditableLineup] {
        let items: [EditableLineup] = [
            EditableLineup(
                id: "rotation",
                name: "Rotation",
                enabled: true,
                deviceIds: ["panel_desk"],
                whenMode: .between,
                startTime: "00:00",
                endTime: "24:00",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 15,
                smartSync: false,
                steps: [
                    EditableStep(pageId: "d0000000000d", dwellMinutes: 15),
                    EditableStep(pageId: "d00000000002", dwellMinutes: 15),
                    EditableStep(pageId: "d00000000001", dwellMinutes: 15),
                    EditableStep(pageId: "d0000000000b", dwellMinutes: 15)
                ]
            ),
            EditableLineup(
                id: "flight_tracker_each_15_min",
                name: "Flight Tracker each 15 min",
                enabled: false,
                deviceIds: ["panel_desk"],
                whenMode: .between,
                startTime: "08:00",
                endTime: "22:00",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 15,
                smartSync: true,
                priority: 10,
                steps: [EditableStep(pageId: "d00000000007", conditions: [LineupCondition.sun(.isDay)])]
            ),
            EditableLineup(
                id: "3_dashboard_rotation",
                name: "3-dashboard rotation",
                enabled: true,
                deviceIds: ["panel_studio"],
                whenMode: .between,
                startTime: "00:00",
                endTime: "24:00",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 15,
                homePageId: "d0000000000c",
                steps: [
                    EditableStep(pageId: "d0000000000c", dwellMinutes: 15),
                    EditableStep(pageId: "d00000000011", dwellMinutes: 15),
                    EditableStep(pageId: "d0000000000f", dwellMinutes: 15)
                ]
            ),
            EditableLineup(
                id: "2_dashboard_rotation",
                name: "2-dashboard rotation",
                enabled: true,
                deviceIds: ["panel_office"],
                whenMode: .between,
                startTime: "00:00",
                endTime: "24:00",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 15,
                homePageId: "d00000000004",
                smartSync: true,
                steps: [
                    EditableStep(pageId: "d00000000004", dwellMinutes: 15),
                    EditableStep(pageId: "d00000000005", dwellMinutes: 15)
                ]
            ),
            EditableLineup(
                id: "kitchen_weather",
                name: "Kitchen Weather",
                enabled: true,
                deviceIds: ["panel_kitchen"],
                whenMode: .between,
                startTime: "00:00",
                endTime: "24:00",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 30,
                homePageId: "d00000000009",
                smartSync: true,
                steps: [
                    EditableStep(pageId: "d00000000009", dwellMinutes: 30),
                    EditableStep(pageId: "d00000000010", dwellMinutes: 30)
                ]
            ),
            EditableLineup(
                id: "headlines_every_15_min",
                name: "Headlines every 15 min",
                enabled: true,
                deviceIds: ["panel_hallway"],
                whenMode: .between,
                startTime: "06:30",
                endTime: "23:30",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 15,
                smartSync: true,
                steps: [EditableStep(pageId: "d00000000008")]
            ),
            EditableLineup(
                id: "poster_rotation_30_min",
                name: "Poster rotation every 30 min",
                enabled: false,
                deviceIds: ["panel_living"],
                whenMode: .between,
                startTime: "07:00",
                endTime: "22:00",
                daysOfWeek: Array(0...6),
                advance: "timer",
                intervalMinutes: 30,
                smartSync: true,
                steps: [
                    EditableStep(pageId: "d0000000000e", dwellMinutes: 30),
                    EditableStep(pageId: "d0000000000a", dwellMinutes: 30)
                ]
            )
        ]
        return Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    }

    public static func sampleViewPayload() -> LineupsViewPayload {
        let nowMin = TimelineMath.currentMinuteOfDay()
        let today = TimelineMath.currentWeekdayIndex()
        let dayAbbr = TimelineMath.weekdayAbbr[today]

        func mkDisplay(
            id: String, name: String, w: Int, h: Int, gamut: String, grey: Int, state: String,
            screen: String, nextAt: String, nextIn: String, refreshes: Int,
            segs: [TimelineSegment], pause: PauseInfo? = nil, inSync: Bool = true
        ) -> DisplayView {
            DisplayView(
                id: id,
                name: name,
                orientation: h > w ? "p" : "l",
                width: w,
                height: h,
                sizeLabel: "\(w)×\(h)",
                spec: gamut,
                link: DisplayLinkInfo(state: state, label: state.capitalized, title: "Demo mode"),
                pause: pause,
                refreshesToday: refreshes,
                onScreen: ScreenInfo(name: screen, since: "4m ago"),
                inSync: inSync,
                nextUpdate: NextUpdateInfo(atLabel: nextAt, inLabel: nextIn, name: screen),
                nextLine: NextLineView(before: "Next:", at: nextAt, after: "in \(nextIn)"),
                showTitle: screen,
                selectedDay: today,
                day: DayBarView(
                    day: today,
                    abbr: dayAbbr,
                    relative: "today",
                    isToday: true,
                    segments: segs,
                    pauses: pause.map {
                        [PauseSegment(startMin: Double($0.startMin), endMin: 1440, title: $0.label)]
                    } ?? []
                ),
                week: (0...6).map { d in
                    DayBarView(day: d, abbr: TimelineMath.weekdayAbbr[d], isToday: d == today, segments: segs)
                },
                gamut: gamut,
                greyLevels: grey
            )
        }

        let quietNight = PauseInfo(label: "23:30–06:30", startMin: 23 * 60 + 30, endMin: 6 * 60 + 30)

        return LineupsViewPayload(
            now: NowInfo(day: today, minute: nowMin, label: TimelineMath.formatHHMM(nowMin), tz: "Europe/London"),
            selectedDay: today,
            lineupCount: 7,
            displays: [
                mkDisplay(
                    id: "panel_desk", name: "Desk", w: 800, h: 480, gamut: "gray_4", grey: 4,
                    state: "live", screen: "Calendar", nextAt: "22:30", nextIn: "14m", refreshes: 96,
                    segs: [TimelineSegment(lineupId: "rotation", lineupName: "Rotation", kind: "cycle", startMin: 0, endMin: 1440, live: true, label: "Rotation (4 pages · 15m)")]
                ),
                mkDisplay(
                    id: "panel_hallway", name: "Hallway", w: 480, h: 800, gamut: "gray_4", grey: 4,
                    state: "live", screen: "Headlines", nextAt: "22:30", nextIn: "12m", refreshes: 68,
                    segs: [TimelineSegment(lineupId: "headlines_every_15_min", lineupName: "Headlines every 15 min", kind: "interval", startMin: 390, endMin: 1410, colorIndex: 1, live: true, label: "Headlines (15m)")],
                    pause: quietNight
                ),
                mkDisplay(
                    id: "panel_living", name: "Living Room", w: 1200, h: 1600, gamut: "spectra_6", grey: 0,
                    state: "sleeping", screen: "Weather Poster", nextAt: "07:00", nextIn: "paused", refreshes: 0,
                    segs: []
                ),
                mkDisplay(
                    id: "panel_kitchen", name: "Kitchen", w: 400, h: 300, gamut: "bwry_4", grey: 0,
                    state: "live", screen: "Rain Radar", nextAt: "22:30", nextIn: "14m", refreshes: 48,
                    segs: [TimelineSegment(lineupId: "kitchen_weather", lineupName: "Kitchen Weather", kind: "cycle", startMin: 0, endMin: 1440, colorIndex: 2, live: true, label: "Kitchen Weather (30m)")]
                ),
                mkDisplay(
                    id: "panel_office", name: "Office", w: 400, h: 300, gamut: "bwry_4", grey: 0,
                    state: "live", screen: "Next Tram", nextAt: "22:30", nextIn: "11m", refreshes: 96,
                    segs: [TimelineSegment(lineupId: "2_dashboard_rotation", lineupName: "2-dashboard rotation", kind: "cycle", startMin: 0, endMin: 1440, colorIndex: 3, live: true, label: "2-dashboard rotation (15m)")]
                ),
                mkDisplay(
                    id: "panel_studio", name: "Studio", w: 400, h: 300, gamut: "bwry_4", grey: 0,
                    state: "live", screen: "Family Events", nextAt: "22:30", nextIn: "13m", refreshes: 96,
                    segs: [TimelineSegment(lineupId: "3_dashboard_rotation", lineupName: "3-dashboard rotation", kind: "cycle", startMin: 0, endMin: 1440, colorIndex: 4, live: true, label: "3-dashboard rotation (15m)")]
                ),
                mkDisplay(
                    id: "panel_bedside", name: "Bedside", w: 1072, h: 1448, gamut: "gray_16", grey: 16,
                    state: "idle", screen: "Reading Corner", nextAt: "—", nextIn: "manual", refreshes: 1,
                    segs: [], inSync: true
                )
            ]
        )
    }

    public static func sampleBatterySeries(for deviceId: String) -> BatterySeriesResponse {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let points: [BatteryPoint] = (0..<24).map { i in
            let offsetMs = Int64(23 - i) * 6 * 3600 * 1000
            let pct = max(18.0, 96.0 - Double(i) * 1.15 + sin(Double(i)) * 0.4)
            let mv = Int(4120 - Double(i) * 14)
            return BatteryPoint(tMs: now - offsetMs, pct: pct, mv: mv)
        }
        return BatterySeriesResponse(deviceId: deviceId, windowDays: 7, series: points, prediction: nil)
    }

    public static func sampleEvents() -> [ServerEvent] {
        let now = Date().timeIntervalSince1970
        return [
            ServerEvent(id: 104, type: "push", timestamp: now - 140, source: "scheduler", target: "panel_hallway", status: "sent", durationS: 2.8, extraSummary: "Headlines · smart sync"),
            ServerEvent(id: 103, type: "render", timestamp: now - 152, source: "composer", target: "d00000000008", status: "ok", durationS: 1.9, extraSummary: "480×800 · gray_4"),
            ServerEvent(id: 102, type: "push", timestamp: now - 420, source: "scheduler", target: "panel_kitchen", status: "sent", durationS: 3.1, extraSummary: "Rain Radar"),
            ServerEvent(id: 101, type: "condition", timestamp: now - 430, source: "evaluator", target: "flight_tracker_each_15_min", status: "ok", durationS: 0.04, extraSummary: "sun.is_day = false")
        ]
    }
}
