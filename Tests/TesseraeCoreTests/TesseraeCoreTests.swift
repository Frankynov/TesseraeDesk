import Foundation
import Testing
@testable import TesseraeCore

@Suite("TimelineMath")
struct TimelineMathTests {
    @Test("Parses 24-hour times including 24:00 when allowed")
    func parseTimes() {
        #expect(TimelineMath.parseHHMM("00:00") == 0)
        #expect(TimelineMath.parseHHMM("06:30") == 390)
        #expect(TimelineMath.parseHHMM("24:00", allow24: true) == 1440)
        #expect(TimelineMath.parseHHMM("24:00", allow24: false) == nil)
        #expect(TimelineMath.parseHHMM("25:00") == nil)
        #expect(TimelineMath.parseHHMM("9:5") == nil)
    }

    @Test("Handles midnight-wrapping active ranges")
    func midnightWrap() {
        let ranges = TimelineMath.activeRanges(start: "22:00", end: "06:00")
        #expect(ranges.count == 2)
        #expect(ranges[0].start == 1320 && ranges[0].end == 1440)
        #expect(ranges[1].start == 0 && ranges[1].end == 360)
    }

    @Test("Computes live wall-clock minute and weekday using server timezone when provided")
    func liveClockTimezone() {
        let utcNoon = Date(timeIntervalSince1970: 1_798_545_600) // 2026-12-29 12:00:00 UTC (Tuesday)
        #expect(TimelineMath.currentMinuteOfDay(date: utcNoon, timeZoneIdentifier: "UTC") == 12 * 60)
        #expect(TimelineMath.currentMinuteOfDay(date: utcNoon, timeZoneIdentifier: "Europe/Prague") == 13 * 60)
        #expect(TimelineMath.currentWeekdayIndex(date: utcNoon, timeZoneIdentifier: "UTC") == 1)
    }

    @Test("Detects cross-midnight overlaps between lineups")
    func overlapDetection() {
        let night = EditableLineup(id: "night", name: "Night", deviceIds: ["d1"], whenMode: .between, startTime: "22:00", endTime: "06:00", daysOfWeek: [0, 1])
        let morning = EditableLineup(id: "morning", name: "Morning", deviceIds: ["d1"], whenMode: .between, startTime: "05:30", endTime: "10:00", daysOfWeek: [0])
        let afternoon = EditableLineup(id: "pm", name: "Afternoon", deviceIds: ["d1"], whenMode: .between, startTime: "12:00", endTime: "18:00", daysOfWeek: [0])
        #expect(TimelineMath.overlaps(lhs: night, rhs: morning, day: 0) == true)
        #expect(TimelineMath.overlaps(lhs: night, rhs: morning, day: 1) == false)
        #expect(TimelineMath.overlaps(lhs: night, rhs: afternoon, day: 0) == false)
    }

    @Test("Formats weekdays cleanly")
    func formatDays() {
        #expect(TimelineMath.formatDays(Array(0...6)) == "Every day")
        #expect(TimelineMath.formatDays([0, 1, 2, 3, 4]) == "Weekdays")
        #expect(TimelineMath.formatDays([5, 6]) == "Weekends")
        #expect(TimelineMath.formatDays([0, 3]) == "Mon, Thu")
        #expect(TimelineMath.formatDays([]) == "No days")
    }

    @Test("Detects quiet-hours overlap across midnight and summarizes wrap windows")
    func quietHoursOverlap() {
        let nightSleep = PauseInfo(
            label: "23:30–06:30",
            startMin: 23 * 60 + 30,
            endMin: 6 * 60 + 30,
            days: Array(repeating: true, count: 7),
            allDay: Array(repeating: false, count: 7)
        )
        #expect(TimelineMath.quietHoursOverlapSummary(start: "07:00", end: "22:00", mode: .between, days: Array(0...6), pause: nightSleep) == nil)
        #expect(TimelineMath.quietHoursOverlapSummary(start: "05:00", end: "01:00", mode: .between, days: Array(0...6), pause: nightSleep) == "23:30–01:00, 05:00–06:30")
        #expect(TimelineMath.quietHoursOverlapSummary(start: "02:00", end: "", mode: .at, days: Array(0...6), pause: nightSleep) == "at 02:00")
        #expect(TimelineMath.quietHoursOverlapSummary(start: "12:00", end: "", mode: .at, days: Array(0...6), pause: nightSleep) == nil)

        let summary = TimelineMath.activeWindowSummary(start: "05:00", end: "01:00")
        #expect(summary?.contains("Wraps past midnight") == true)
        #expect(summary?.contains("01:00–05:00") == true)

        let lineup = EditableLineup(
            id: "w", name: "Weather", enabled: true, deviceIds: ["e1004"],
            whenMode: .between, startTime: "06:00", endTime: "01:00",
            daysOfWeek: Array(0...6), steps: [EditableStep(pageId: "p1")]
        )
        let issues = ScheduleConflictChecker.validate(
            lineups: [lineup],
            displayNames: ["e1004": "E1004"],
            displayPauses: ["e1004": nightSleep]
        )
        #expect(issues.contains { $0.severity == .warning && $0.title.contains("quiet hours on E1004") })
    }

    @Test("Generates continuous cadence slices across midnight-wrapping rotations")
    func cadenceSlicesAcrossMidnight() {
        let lineup = EditableLineup(
            id: "rot", name: "Weather + Immich", enabled: true, deviceIds: ["e1004"],
            whenMode: .between, startTime: "05:00", endTime: "01:00",
            daysOfWeek: Array(0...6), intervalMinutes: 30,
            steps: [EditableStep(pageId: "weather", dwellMinutes: 30), EditableStep(pageId: "immich", dwellMinutes: 30)]
        )
        let slices = TimelineMath.cadenceSlices(for: lineup, day: 0, nowMinute: 22 * 60 + 30, isToday: true)
        #expect(!slices.isEmpty)
        // Sleep gap 01:00 (60) .. 05:00 (300) must contain NO slices
        #expect(slices.allSatisfy { $0.endMin <= 60 || $0.startMin >= 300 })
        // Step at 05:00 must be step 0 ("weather")
        #expect(slices.first(where: { $0.startMin == 300 })?.pageId == "weather")
        // Current step at 22:30 (17.5h = 1050m after 05:00 -> odd 30m slot -> "immich")
        #expect(TimelineMath.currentStepIndex(for: lineup, day: 0, minute: 22 * 60 + 30) == 1)

        // 2×15m rotation across 24h must alternate both steps (never coalesce onto step 0!)
        let twoBy15 = EditableLineup(
            id: "office", name: "2-dashboard rotation", enabled: true, deviceIds: ["p1"],
            whenMode: .between, startTime: "00:00", endTime: "24:00",
            daysOfWeek: Array(0...6), intervalMinutes: 15,
            steps: [EditableStep(pageId: "a", dwellMinutes: 15), EditableStep(pageId: "b", dwellMinutes: 15)]
        )
        let fastSlices = TimelineMath.cadenceSlices(for: twoBy15, day: 0)
        #expect(fastSlices.contains { $0.pageId == "a" })
        #expect(fastSlices.contains { $0.pageId == "b" })
    }

    @Test("Builds priority-ordered stacked schedule lanes with preemption and conflict flags")
    func stackedScheduleLanes() {
        let base = EditableLineup(
            id: "base", name: "Rotation", enabled: true, deviceIds: ["d1"],
            whenMode: .between, startTime: "00:00", endTime: "24:00",
            daysOfWeek: Array(0...6), intervalMinutes: 15, priority: 0,
            steps: [EditableStep(pageId: "p1"), EditableStep(pageId: "p2")]
        )
        let high = EditableLineup(
            id: "high", name: "Flight Tracker", enabled: true, deviceIds: ["d1"],
            whenMode: .between, startTime: "08:00", endTime: "22:00",
            daysOfWeek: Array(0...6), intervalMinutes: 15, priority: 10,
            steps: [EditableStep(pageId: "p3")]
        )
        let lanes = TimelineMath.buildScheduleLanes(for: [base, high], day: 0)
        #expect(lanes.count == 2)
        #expect(lanes[0].lineup.id == "high")
        #expect(lanes[0].preemptions.isEmpty)
        #expect(lanes[0].hasConflict == false)
        #expect(lanes[1].lineup.id == "base")
        #expect(lanes[1].preemptions.count == 1)
        #expect(lanes[1].preemptions[0].startMin == 8 * 60)
        #expect(lanes[1].preemptions[0].endMin == 22 * 60)
        #expect(lanes[1].preemptions[0].winnerPriority == 10)
        #expect(lanes[1].preemptions[0].isConflict == false)

        // Equal priority triggers conflict marker on both lanes
        var tie = high
        tie.priority = 0
        let tiedLanes = TimelineMath.buildScheduleLanes(for: [base, tie], day: 0)
        #expect(tiedLanes.allSatisfy { $0.hasConflict })
        #expect(tiedLanes.allSatisfy { $0.preemptions.first?.isConflict == true })
    }
}

@Suite("StagingEngine & Conflicts")
struct StagingAndConflictTests {
    @Test("Stages add, modify, delete, and revert cleanly")
    func stagingLifecycle() {
        let orig = EditableLineup(id: "a", name: "Alpha", enabled: true, deviceIds: ["d1"], steps: [EditableStep(pageId: "p1")])
        var engine = StagingEngine(baseline: ["a": orig])
        #expect(engine.hasPendingChanges == false)

        var mod = orig
        mod.enabled = false
        engine.upsertDraft(mod)
        #expect(engine.pendingCount == 1)
        #expect(engine.changeKind(for: "a") == .modified)

        let added = EditableLineup(id: "b", isNew: true, name: "Beta", deviceIds: ["d1"], steps: [EditableStep(pageId: "p2")])
        engine.upsertDraft(added)
        #expect(engine.pendingCount == 2)
        #expect(engine.changeKind(for: "b") == .added)

        engine.revert(id: "a")
        #expect(engine.changeKind(for: "a") == nil)
        #expect(engine.pendingCount == 1)

        engine.markDeleted(id: "a")
        #expect(engine.changeKind(for: "a") == .deleted)
        engine.restoreDeleted(id: "a")
        #expect(engine.changeKind(for: "a") == nil)
    }

    @Test("Detects equal-priority clash and priority unreachable step")
    func conflictChecks() {
        let l1 = EditableLineup(
            id: "l1", name: "Morning A", enabled: true, deviceIds: ["d1"],
            whenMode: .between, startTime: "08:00", endTime: "12:00", daysOfWeek: [0],
            priority: 0, steps: [EditableStep(pageId: "p1")]
        )
        let l2 = EditableLineup(
            id: "l2", name: "Morning B", enabled: true, deviceIds: ["d1"],
            whenMode: .between, startTime: "10:00", endTime: "14:00", daysOfWeek: [0],
            priority: 0, steps: [EditableStep(pageId: "p2")]
        )
        let prio = EditableLineup(
            id: "p", name: "Priority Test", enabled: false, deviceIds: ["d2"],
            whenMode: .between, startTime: "00:00", endTime: "24:00", advanceMode: .priority,
            steps: [EditableStep(pageId: "p1"), EditableStep(pageId: "p2", conditions: [.sun(.isDay)])]
        )

        let issues = ScheduleConflictChecker.validate(lineups: [l1, l2, prio], displayNames: ["d1": "Desk"])
        #expect(issues.contains { $0.severity == .error && $0.title.contains("Schedule clash") })
        #expect(issues.contains { $0.severity == .warning && $0.title.contains("Unreachable step") })
    }

    @Test("Applying a preset stages diffs instead of wiping baseline")
    func presetApply() {
        let base = EditableLineup(id: "a", revision: "rev1", name: "Alpha", enabled: true, deviceIds: ["d1"], steps: [EditableStep(pageId: "p1")])
        var engine = StagingEngine(baseline: ["a": base])
        var paused = base
        paused.enabled = false
        let preset = LineupPreset(name: "Vacation", lineups: [paused])
        engine.applyPreset(preset)
        #expect(engine.pendingCount == 1)
        #expect(engine.stagedChanges.first?.kind == .modified)
        #expect(engine.stagedChanges.first?.after?.revision == "rev1")
    }

    @Test("Filters display lineups strictly by baseline vs working staged state")
    func liveVsAfterDeployFilter() {
        let base = EditableLineup(id: "a", name: "Alpha", enabled: true, deviceIds: ["d1"], steps: [EditableStep(pageId: "p1")])
        let doomed = EditableLineup(id: "b", name: "Beta", enabled: true, deviceIds: ["d1"], steps: [EditableStep(pageId: "p2")])
        var engine = StagingEngine(baseline: ["a": base, "b": doomed])

        var edited = base
        edited.enabled = false
        engine.upsertDraft(edited)
        engine.markDeleted(id: "b")
        engine.upsertDraft(EditableLineup(id: "c", isNew: true, name: "Gamma", enabled: true, deviceIds: ["d1"], steps: [EditableStep(pageId: "p3")]))

        let live = engine.lineups(forDisplay: "d1", includeStaged: false)
        #expect(live.map(\.id).sorted() == ["a", "b"])
        #expect(live.first { $0.id == "a" }?.enabled == true)

        let afterDeploy = engine.lineups(forDisplay: "d1", includeStaged: true)
        #expect(afterDeploy.map(\.id).sorted() == ["a", "c"])
        #expect(afterDeploy.first { $0.id == "a" }?.enabled == false)
    }
}

@Suite("Conditions & HTML Island Parsing")
struct ConditionAndParsingTests {
    @Test("Round-trips all 3 Tesserae condition kinds")
    func conditionRoundTrip() {
        let ha = LineupCondition.haEntity("sensor.temp", op: .greater, value: "21.5", ifUnknown: "fail")
        var haNum = ha
        haNum.numberValue = 21.5
        let haJSON = haNum.toTesseraeJSON()
        let haParsed = LineupCondition.fromTesseraeJSON(haJSON)
        #expect(haParsed?.sourceKind == .haEntity)
        #expect(haParsed?.operatorName == ">")
        #expect(haParsed?.numberValue == 21.5)
        #expect(haParsed?.ifUnknown == "fail")

        let tw = LineupCondition.timeWindow(start: "09:00", end: "17:30", days: [0, 1, 2, 3, 4])
        let twParsed = LineupCondition.fromTesseraeJSON(tw.toTesseraeJSON())
        #expect(twParsed?.startLocal == "09:00")
        #expect(twParsed?.endLocal == "17:30")
        #expect(twParsed?.daysOfWeek == [0, 1, 2, 3, 4])

        let sun = LineupCondition.sun(.afterSunset, offsetMinutes: -20)
        let sunParsed = LineupCondition.fromTesseraeJSON(sun.toTesseraeJSON())
        #expect(sunParsed?.operatorName == "after_sunset")
        #expect(sunParsed?.offsetMinutes == -20)
    }

    @Test("Parses dxe-data JSON island from /decks/<id>/edit HTML")
    func editorStateExtraction() {
        let html = """
        <html><body>
        <script type="application/json" id="dxe-data">{"deckId":"rotation","name":"Rotation","enabled":true,"revision":"abc123","when":{"mode":"between","start":"00:00","end":"24:00","days":[0,1,2,3,4,5,6],"kind":"cycle"},"advance":"timer","interval":15,"home":"","timeout":0,"smartSync":true,"lead":10,"priority":5,"mode":"scheduled","minHold":5,"cadence":15,"displays":["panel_desk"],"steps":[{"id":"d0000000000d","dwell":15,"override":null,"conditions":[{"source_kind":"sun","source_id":"","operator":"is_day","value":{"offset_minutes":0},"if_unknown":"pass"}]}]}</script>
        </body></html>
        """
        let json = TesseraeClient.extractEditorStateJSON(from: html)
        #expect(json != nil)
        let lineup = json.flatMap { TesseraeClient.parseEditableLineup(from: $0) }
        #expect(lineup?.id == "rotation")
        #expect(lineup?.revision == "abc123")
        #expect(lineup?.smartSync == true)
        #expect(lineup?.priority == 5)
        #expect(lineup?.steps.count == 1)
        #expect(lineup?.steps.first?.conditions.count == 1)
        #expect(lineup?.steps.first?.conditions.first?.operatorName == "is_day")
    }

    @Test("Decodes partial view.json defensively")
    func defensiveViewDecode() throws {
        let raw = """
        {"now":{"day":6,"minute":1320,"label":"22:00"},"displays":[{"id":"d1","name":"Desk","width":800,"height":480,"link":{"state":"live"}}]}
        """.data(using: .utf8)!
        let vm = try JSONDecoder().decode(LineupsViewPayload.self, from: raw)
        #expect(vm.displays.count == 1)
        #expect(vm.displays[0].isOnline == true)
        #expect(vm.displays[0].aspectRatio == 800.0 / 480.0)
    }

    @Test("Decodes exact Tesserae v0.581.0 view.json shape")
    func exactServerViewDecode() throws {
        let raw = """
        {
          "schema_version": 1,
          "time_cycle": "h23",
          "selected_day": 6,
          "fold_default": true,
          "lineup_count": 1,
          "now": {"epoch": 1798406285.0, "iso": "2026-12-27T22:18:05+01:00", "weekday": 6, "minute": 1338, "hhmm": "22:18", "tz": "Europe/London"},
          "displays": [
            {
              "id": "panel_hallway",
              "name": "Sticky",
              "icon": "panel",
              "orientation": "p",
              "width": 480,
              "height": 800,
              "size_label": "480×800",
              "spec": "4-gray",
              "link": {"mode": "connected", "connected": true, "live": true, "label": "Online", "title": "Connected", "checkin_minutes": null, "next_checkin": null},
              "pause": {"start": "23:30", "end": "06:30", "label": "23:30–06:30", "title": "Quiet", "start_min": 1410, "end_min": 390, "days": [true,true,true,true,true,true,true], "all_day": [false,false,false,false,false,false,false]},
              "refreshes_today": 60,
              "on_screen": {"dashboard_id": "d00000000008", "name": "La Une", "thumb_url": "/pages/canvas/c/d00000000008/preview.png", "width": 480, "height": 800, "aspect": "480/800", "orientation": "p", "since": "22:15", "missing": false},
              "on_screen_known": true,
              "in_sync": true,
              "next_update": {"dashboard_id": "d00000000008", "name": "La Une", "lineup_id": "la_une", "at_epoch": 1798407000.0, "at_label": "22:30", "push_at_label": "22:30", "reason": "interval", "text": "at 22:30", "warn": false, "held": false, "from_label": "22:15", "pct": 20, "in_label": "in 12m", "then_text": null},
              "next_line": {"before": "Next:", "at": "22:30", "after": "La Une", "title": "Next update", "before_parts": [{"text": "Next:", "dashboard_id": null}]},
              "day": {"weekday": 6, "label": "Sun", "relative": "today", "is_today": true, "now_min": 1338, "now_pct": 92.9, "now_label": "22:18", "segments": [{"lineup_id": "la_une", "lineup_name": "La Une", "kind": "interval", "start_min": 390, "end_min": 1410, "left_pct": 27.1, "width_pct": 70.8, "live": true, "planned": false, "title": "La Une", "label": "La Une", "ticks": [], "points": [], "lane": 0, "state": "live"}], "pause": [{"start_min": 1410, "end_min": 1440, "left_pct": 97.9, "width_pct": 2.1, "title": "Quiet 23:30–06:30", "over": []}], "aria_label": "Sunday", "absent": [], "lanes": 1},
              "week": [],
              "lineups": [{
                "id": "la_une",
                "name": "La Une",
                "display_id": "panel_hallway",
                "kind": "interval",
                "badge": "Interval",
                "mode_label": "Interval",
                "enabled": true,
                "status": "live",
                "status_label": "Live",
                "holding": false,
                "days": [true,true,true,true,true,true,true],
                "days_label": "Every day",
                "days_text": "every day",
                "window": {"start": "06:30", "end": null, "label": "at 06:30", "start_min": 390, "end_min": 390, "is_point": true, "wraps": false, "overlaps_pause": false, "pause_title": null, "editable": true},
                "step_count": 1,
                "step_minutes": 15,
                "step_label": "15m",
                "cycle_minutes": 15,
                "cycle_label": "15m",
                "refreshes_today": 60,
                "next_run": {"epoch": 1798407000.0, "week_minute": 1350, "hhmm": "22:30", "weekday": 6, "day_label": "today", "main": "today 22:30", "sub": "in 12m", "text": "next today 22:30", "lands": "22:30", "held": false, "note": ""},
                "steps": [],
                "warnings": [],
                "priority_mode": false,
                "missing_count": 0
              }]
            }
          ],
          "unassigned": []
        }
        """.data(using: .utf8)!
        let vm = try JSONDecoder().decode(LineupsViewPayload.self, from: raw)
        #expect(vm.now.day == 6)
        #expect(vm.now.label == "22:18")
        #expect(vm.displays.count == 1)
        #expect(vm.displays[0].link.state == "live")
        #expect(vm.displays[0].pause?.days.count == 7)
        #expect(vm.displays[0].day.pauses.count == 1)
        #expect(vm.displays[0].day.pauses[0].label == "Quiet 23:30–06:30")
        #expect(vm.displays[0].nextUpdate?.label == "22:30 (in 12m)")
        #expect(vm.displays[0].nextLine.text == "Next: 22:30 La Une")
        #expect(vm.displays[0].lineups.first?.window?.end == nil)
        #expect(vm.displays[0].lineups.first?.nextRun?.main == "today 22:30")
    }

    @Test("Round-trips SnapshotCache and rejects mismatched server URL")
    func snapshotCacheRoundTrip() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ts_cache_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let snap = CachedWorkspaceSnapshot(
            serverURL: "http://example.local:8765/",
            viewPayload: DemoFixtures.sampleViewPayload(),
            lineups: DemoFixtures.sampleEditableLineups(),
            dashboards: DemoFixtures.sampleDashboards
        )
        SnapshotCache.save(snap, to: tmp)
        let loaded = SnapshotCache.load(forServerURL: "http://example.local:8765", from: tmp)
        #expect(loaded != nil)
        #expect(loaded?.lineups.count == snap.lineups.count)
        #expect(loaded?.dashboards.count == snap.dashboards.count)
        #expect(SnapshotCache.load(forServerURL: "http://10.0.0.1:8766", from: tmp) == nil)
    }

    @Test("Parses historical events from /events HTML and decodes battery card.json prediction")
    func eventsAndBatteryCard() throws {
        let html = """
        <li class="dx-inset-row dx-event-row dx-event-row--push" data-event-id="42"
            data-lf-level="ok" data-sort-time="1798410000.5" data-sort-dur="1.42">
          <button type="button" class="dx-event-summary">
            <div class="dx-event-head">
              <span class="dx-pill dx-event-type">push</span>
              <span class="dx-status-pill">sent</span>
              <span class="dx-event-source">scheduler</span>
              <code class="dx-event-target">panel_hallway</code>
            </div>
            <div class="dx-event-meta">
              <code class="dx-event-digest">abc123def456</code>
            </div>
          </button>
        </li>
        """
        let parsed = TesseraeClient.parseEventsHTML(html)
        #expect(parsed.count == 1)
        #expect(parsed[0].id == 42)
        #expect(parsed[0].type == "push")
        #expect(parsed[0].status == "sent")
        #expect(parsed[0].target == "panel_hallway")
        #expect(parsed[0].durationS == 1.42)

        let cardRaw = """
        {"series":[{"t_ms":1798410000000,"pct":79,"mv":3860}],"prediction":{"days_to_empty":28.4,"slope_per_day":-1.2,"is_charging":false}}
        """.data(using: .utf8)!
        let card = try JSONDecoder().decode(BatterySeriesResponse.self, from: cardRaw)
        #expect(card.series.count == 1)
        #expect(card.prediction?.daysRemaining == 28.4)
        #expect(card.prediction?.pctPerDay == -1.2)
        #expect(card.prediction?.isCharging == false)
    }

    @Test("ConnectionSettings stays backward-compatible and tracks recent servers")
    func connectionSettingsRecentServers() throws {
        #expect(ConnectionSettings.defaultURL.isEmpty)
        let legacyJSON = #"{"serverURL":"http://tesserae.local:8765","username":"tesserae","refreshCadence":30,"liveEventsEnabled":true,"appearance":"system"}"#.data(using: .utf8)!
        var decoded = try JSONDecoder().decode(ConnectionSettings.self, from: legacyJSON)
        #expect(decoded.serverURL == "http://tesserae.local:8765")
        #expect(decoded.recentServerURLs.isEmpty)

        decoded.recordRecentServer("http://tesserae.local:8765/")
        decoded.recordRecentServer("http://host2.local:8765")
        decoded.recordRecentServer("http://tesserae.local:8765")
        #expect(decoded.recentServerURLs == ["http://tesserae.local:8765", "http://host2.local:8765"])
    }

    @Test("Extracts condition decision notes, raw event JSON, and server version")
    func eventInspectorAndVersion() {
        let html = """
        <li class="dx-event-row" data-event-id="99" data-lf-level="ok" data-sort-time="1798410100" data-sort-dur="0.45">
          <div class="dx-event-head">
            <span class="dx-event-type">conditions</span>
            <span class="dx-status-pill">skipped</span>
            <span class="dx-event-source">scheduler</span>
            <code class="dx-event-target">e1004</code>
          </div>
          <div class="dx-event-expand">
            <div class="event-conditions">
              <div class="event-conditions-head">Conditions evaluated (1 of 2 passed)</div>
              <ul class="event-conditions-list">
                <li>PASS sun is_day</li>
                <li>FAIL sensor.temp &gt; 21.5 (observed 19.8)</li>
              </ul>
            </div>
            <script type="application/json" data-event-json>{"id":99,"type":"conditions","status":"skipped","target":"e1004"}</script>
          </div>
        </li>
        """
        let parsed = TesseraeClient.parseEventsHTML(html)
        #expect(parsed.count == 1)
        #expect(parsed[0].conditionNotes.count == 3)
        #expect(parsed[0].conditionNotes[0].contains("1 of 2 passed"))
        #expect(parsed[0].conditionNotes[2] == "FAIL sensor.temp > 21.5 (observed 19.8)")
        #expect(parsed[0].rawPayloadJSON.contains("\"type\" : \"conditions\""))

        let loginHTML = #"<link rel="icon" href="/static/brand/favicon.svg?v=0.581.0-20306502f5">"#
        #expect(TesseraeClient.extractServerVersion(from: loginHTML) == "0.581.0")
    }

    @Test("Exports and imports presets as array or single preset JSON")
    func presetExportImport() throws {
        let p = LineupPreset(
            name: "Guests",
            notes: "Keep bright dashboard all day",
            lineups: [EditableLineup(id: "g1", name: "Welcome", deviceIds: ["d1"], steps: [EditableStep(pageId: "p1")])]
        )
        let arrayData = try PresetStore.exportData([p])
        let importedList = try PresetStore.importPresets(from: arrayData)
        #expect(importedList.count == 1)
        #expect(importedList[0].name == "Guests")
        #expect(importedList[0].lineups.count == 1)

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let singleData = try enc.encode(p)
        let importedSingle = try PresetStore.importPresets(from: singleData)
        #expect(importedSingle.count == 1)
        #expect(importedSingle[0].notes == "Keep bright dashboard all day")
    }

    @Test("Enforces same-origin image URLs, safe path segments, and local HTTP classification")
    func securityHelpers() throws {
        let base = URL(string: "http://tesserae.local:8765")!
        #expect(TesseraeClient.resolveSameOriginImageURL("/pages/a/preview.png", baseURL: base)?.absoluteString == "http://tesserae.local:8765/pages/a/preview.png")
        #expect(TesseraeClient.resolveSameOriginImageURL("http://tesserae.local:8765/x.png", baseURL: base) != nil)
        #expect(TesseraeClient.resolveSameOriginImageURL("http://evil.example/x.png", baseURL: base) == nil)
        #expect(TesseraeClient.resolveSameOriginImageURL("https://tesserae.local:8765/x.png", baseURL: base) == nil)
        #expect(TesseraeClient.resolveSameOriginImageURL("//evil.example/x.png", baseURL: base) == nil)
        #expect(TesseraeClient.resolveSameOriginImageURL("file:///etc/passwd", baseURL: base) == nil)

        #expect(TesseraeClient.encodePathSegment("reterminal_e1004") == "reterminal_e1004")
        #expect(TesseraeClient.encodePathSegment("../admin") == "..%2Fadmin")
        #expect(TesseraeClient.encodePathSegment("..") == nil)
        #expect(TesseraeClient.encodePathSegment(".") == nil)
        #expect(TesseraeClient.encodePathSegment("") == nil)

        let lan = ConnectionSettings(serverURL: "http://tesserae.local:8765")
        #expect(lan.isPlainHTTP == true && lan.isLocalHost == true)
        let rfc1918 = ConnectionSettings(serverURL: "http://10.0.1.5:8765")
        #expect(rfc1918.isPlainHTTP == true && rfc1918.isLocalHost == true)
        let remote = ConnectionSettings(serverURL: "http://example.com:8765")
        #expect(remote.isPlainHTTP == true && remote.isLocalHost == false)
        let secure = ConnectionSettings(serverURL: "https://example.com")
        #expect(secure.isPlainHTTP == false)
    }

    @Test("Evaluates fresh, stale, and offline heartbeat status accurately")
    func heartbeatEvaluation() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let sleeping = DisplayView(
            id: "d1", name: "Hallway",
            link: DisplayLinkInfo(label: "Wakes every 15 min", mode: "sleeps", checkinMinutes: 15)
        )
        let fresh = HeartbeatStatus.evaluate(display: sleeping, lastTelemetryDate: now.addingTimeInterval(-600), now: now)
        #expect(fresh.health == .ok && !fresh.isWarning)

        let stale = HeartbeatStatus.evaluate(display: sleeping, lastTelemetryDate: now.addingTimeInterval(-3 * 86_400 - 3600), now: now)
        #expect(stale.health == .stale && stale.isWarning)
        #expect(stale.summary == "No heartbeat · 3d 1h")

        let offlineDisplay = DisplayView(
            id: "d2", name: "Reader",
            link: DisplayLinkInfo(label: "Offline", mode: "unknown")
        )
        let offline = HeartbeatStatus.evaluate(display: offlineDisplay, lastTelemetryDate: nil, now: now)
        #expect(offline.health == .offline && offline.summary == "No heartbeat")
        #expect(offlineDisplay.link.state == "offline")

        let staleCheckedIn = DisplayLinkInfo(label: "Checked in 4h ago", mode: "connected", connected: true, live: false)
        #expect(staleCheckedIn.state == "stale")
    }

    @Test("Parses firmware installed/available versions and detects newer releases")
    func firmwareHTMLParsing() {
        let html = """
        <tr data-lf-item
            data-lf-text="sticky panel_hallway 1.8.0 1.9.2"
            data-lf-status="available"
            data-lf-auto="off"
            data-sort-name="Sticky"
            data-sort-installed="1.8.0"
            data-sort-available="1.9.2"
            data-sort-status="available">
          <td><span>Sticky</span></td>
          <td><code>v1.8.0</code></td>
          <td><a href="https://github.com/dmellok/tesserae/releases/tag/v1.9.2"><code>v1.9.2</code></a></td>
        </tr>
        <tr data-lf-item
            data-lf-text="seed reterminal_e1001_abc 2.0.1 2.0.1"
            data-lf-status="current"
            data-lf-auto="on"
            data-sort-name="Desk"
            data-sort-installed="2.0.1"
            data-sort-available="2.0.1"
            data-sort-status="current">
          <td><span>Seed</span></td>
        </tr>
        """
        let rows = TesseraeClient.parseFirmwareHTML(html)
        #expect(rows.count == 2)
        #expect(rows[0].displayInstalled == "v1.8.0")
        #expect(rows[0].displayAvailable == "v1.9.2")
        #expect(rows[0].updateAvailable == true)
        #expect(rows[0].releaseURL == "https://github.com/dmellok/tesserae/releases/tag/v1.9.2")
        #expect(rows[0].matchesId("panel_hallway") == true)
        #expect(rows[1].updateAvailable == false)
        #expect(rows[1].autoUpdate == true)
        #expect(DeviceFirmwareStatus.isNewerVersion("1.10.0", than: "1.9.2") == true)
        #expect(DeviceFirmwareStatus.isNewerVersion("1.9.2", than: "1.9.2") == false)
    }

    @Test("Evaluates sync state honestly across in-sync, queued, manual override, and held panels")
    func syncStatusEvaluation() {
        let rot = EditableLineup(
            id: "office_rot",
            name: "Office Rotation",
            enabled: true,
            deviceIds: ["p1"],
            whenMode: .between,
            startTime: "06:00",
            endTime: "23:00",
            steps: [EditableStep(pageId: "home")]
        )

        let inSyncDisplay = DisplayView(
            id: "p1",
            name: "Office",
            inSync: true,
            nextUpdate: NextUpdateInfo(atLabel: "12:15", inLabel: "in 12m", lineupId: "office_rot")
        )
        let inSync = DisplaySyncStatus.evaluate(display: inSyncDisplay, activeLineups: [rot])
        #expect(inSync.kind == .inSync)
        #expect(inSync.isActionable == false)
        #expect(inSync.canResumeNow == false)

        let queuedDisplay = DisplayView(
            id: "p1",
            name: "Office",
            inSync: false,
            queued: QueuedInfo(dashboardId: "home", name: "Home Board", sentAt: "12:00", lands: "12:15"),
            nextUpdate: NextUpdateInfo(atLabel: "12:15", inLabel: "in 12m", lineupId: "office_rot")
        )
        let queued = DisplaySyncStatus.evaluate(display: queuedDisplay, activeLineups: [rot])
        #expect(queued.kind == .queued)
        #expect(queued.badgeLabel == "Queued · 12:15")
        #expect(queued.shortBadgeLabel == "Queued 12:15")
        #expect(queued.canResumeNow == false)

        let overrideDisplay = DisplayView(
            id: "p1",
            name: "Office",
            onScreen: ScreenInfo(dashboardId: "photo", name: "Family Photo"),
            inSync: false,
            nextUpdate: NextUpdateInfo(atLabel: "12:30", inLabel: "in 18m", lineupId: "office_rot")
        )
        let manual = DisplaySyncStatus.evaluate(display: overrideDisplay, activeLineups: [rot])
        #expect(manual.kind == .manualOverride)
        #expect(manual.badgeLabel == "Manual · resumes 12:30")
        #expect(manual.shortBadgeLabel == "Manual · 12:30")
        #expect(manual.targetLineupId == "office_rot")
        #expect(manual.canResumeNow == true)
        #expect(manual.headline.contains("Family Photo"))
        #expect(manual.detail.contains("Office Rotation"))

        let heldDisplay = DisplayView(
            id: "p1",
            name: "Office",
            inSync: false,
            nextUpdate: NextUpdateInfo(atLabel: "12:48", inLabel: "in 40m", lineupId: "office_rot", held: true)
        )
        let held = DisplaySyncStatus.evaluate(display: heldDisplay, activeLineups: [])
        #expect(held.kind == .held)
        #expect(held.badgeLabel == "Held until 12:48")
        #expect(held.shortBadgeLabel == "Held · 12:48")
        #expect(held.canResumeNow == false)
        #expect(held.detail.contains("timed hold"))

        let heldWithLineup = DisplaySyncStatus.evaluate(display: heldDisplay, activeLineups: [rot])
        #expect(heldWithLineup.canResumeNow == true)
        #expect(heldWithLineup.targetLineupName == "Office Rotation")
        #expect(heldWithLineup.detail.contains("hold timer"))

        let noLineupOverride = DisplayView(id: "p1", name: "Office", inSync: false)
        let orphaned = DisplaySyncStatus.evaluate(display: noLineupOverride, activeLineups: [])
        #expect(orphaned.kind == .manualOverride)
        #expect(orphaned.badgeLabel == "Manual override")
        #expect(orphaned.canResumeNow == false)
    }

    @Test("fetchAllEditorData propagates cancellation instead of returning an empty bundle")
    func fetchAllEditorDataPropagatesCancellation() async {
        let client = TesseraeClient(serverURL: "http://127.0.0.1:9")
        let task = Task {
            try await client.fetchAllEditorData(deckIds: ["rot_a", "rot_b"])
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Expected CancellationError or network error, got empty/success bundle")
        } catch is CancellationError {
            // Expected — prevents callers from overwriting good cached lineups/dashboards with empty results.
        } catch {
            // Acceptable if cancellation landed after URLError.cancelled or immediate network failure.
        }
    }
}
