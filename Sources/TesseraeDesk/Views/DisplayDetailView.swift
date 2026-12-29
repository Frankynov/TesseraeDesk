import SwiftUI
import Charts
import TesseraeCore

public struct DisplayDetailView: View {
    @Environment(AppState.self) private var appState
    public let display: DisplayView
    @State private var hoveredBatteryPoint: BatteryPoint?
    @State private var isResuming = false

    public init(display: DisplayView) {
        self.display = display
    }

    private var myLineups: [EditableLineup] {
        appState.lineups(forDisplay: display.id)
    }

    private var hw: DeviceHardwareInfo? {
        appState.hardwareInfoByDevice[display.id]
    }

    private var battery: BatterySeriesResponse? {
        appState.batteryByDevice[display.id]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroSection
                timelineSection
                if let battery, !battery.series.isEmpty {
                    batteryChartSection(battery)
                }
                lineupsSection
            }
            .padding(22)
        }
    }

    // MARK: - Hero Bezel + Live Telemetry

    private var heroSection: some View {
        let hb = appState.heartbeatStatus(for: display)
        let hbColor: Color = hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval
        let sync = appState.syncStatus(for: display)
        let syncColor = syncColor(for: sync.kind)
        let syncIcon = syncIcon(for: sync.kind)

        return HStack(alignment: .top, spacing: 22) {
            // Framed physical e-ink panel preview
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(StudioPalette.bezelColor)
                        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    AuthenticatedImage(
                        path: display.previewThumbURL,
                        aspectRatio: CGFloat(display.aspectRatio),
                        placeholderTitle: display.onScreen?.name ?? display.name
                    )
                    .padding(11)
                }
                .frame(width: display.isPortrait ? 186 : 270)

                Text("\(display.sizeLabel) · \(display.isPortrait ? "Portrait" : "Landscape")")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text(display.name)
                        .font(.system(size: 22, weight: .semibold))
                    Text(display.link.label.isEmpty ? display.link.state.capitalized : display.link.label)
                        .inkBadge(color: StudioPalette.colorForStatus(display.link.state))
                    if sync.isActionable {
                        Label(sync.badgeLabel, systemImage: syncIcon)
                            .inkBadge(color: syncColor)
                    }
                    Spacer()
                    Menu {
                        let bound = appState.dashboards.filter { !$0.missing && $0.deviceIds.contains(display.id) }
                        if !bound.isEmpty {
                            Section("Bound to \(display.name)") {
                                ForEach(bound) { dash in
                                    Menu(dash.name) {
                                        ForEach(SendHoldOption.allCases) { hold in
                                            Button(hold.displayName) {
                                                Task { await appState.pushDashboardNow(pageId: dash.id, pageName: dash.name, hold: hold, preferredDisplayId: display.id) }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        if appState.hasMCPTokenConfigured {
                            let others = appState.dashboards.filter { !$0.missing && !$0.deviceIds.contains(display.id) }
                            if !others.isEmpty {
                                Section("Other Dashboards (MCP)") {
                                    ForEach(others) { dash in
                                        Button(dash.name) {
                                            Task { await appState.pushDashboardNow(pageId: dash.id, pageName: dash.name, targetDeviceIds: [display.id], preferredDisplayId: display.id) }
                                        }
                                    }
                                }
                            }
                        }
                        if bound.isEmpty && !appState.hasMCPTokenConfigured {
                            Text("No dashboards bound to \(display.name) yet.")
                        }
                    } label: {
                        Label("Push Dashboard", systemImage: "arrow.up.forward.square")
                    }
                    .menuStyle(.borderedButton)
                    .fixedSize()
                    .help("Send a dashboard straight to \(display.name) right now")

                    Button {
                        appState.newLineupDefaultDisplayId = display.id
                        appState.showNewLineupSheet = true
                    } label: {
                        Label("New Lineup", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }

                if sync.isActionable {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: syncIcon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(syncColor)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sync.headline)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(sync.detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if sync.canResumeNow {
                            Button {
                                guard !isResuming else { return }
                                isResuming = true
                                Task {
                                    defer { isResuming = false }
                                    await appState.resumeLineup(for: display)
                                }
                            } label: {
                                if isResuming {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label("Resume Lineup Now", systemImage: "play.fill")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(syncColor)
                            .controlSize(.small)
                            .disabled(isResuming)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(syncColor.opacity(0.095)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(syncColor.opacity(0.32), lineWidth: 0.9))
                }

                HStack(spacing: 10) {
                    GamutSwatchView(gamut: display.gamut, greyLevels: display.greyLevels)
                    let fwInfo = appState.firmwareStatus(for: display)
                    if let fwInfo, !fwInfo.displayInstalled.isEmpty {
                        if fwInfo.updateAvailable {
                            Text("FW \(fwInfo.displayInstalled) → \(fwInfo.displayAvailable)")
                                .inkBadge(color: StudioPalette.inkInterval)
                        } else {
                            Text("FW \(fwInfo.displayInstalled)")
                                .neutralTag()
                        }
                    } else if let fw = hw?.firmwareVersion {
                        Text("FW \(DeviceFirmwareStatus.formatVersion(fw))").neutralTag()
                    }
                    if hw?.touch == true {
                        Text("Touch").neutralTag()
                    }
                    if let ov = hw?.overlay {
                        Text("Overlay v\(ov.schema) · \(ov.maxTargets) zones").neutralTag()
                    }
                    if let cache = hw?.deckCache {
                        Text("SD \(cache.capacityBytes / (1024 * 1024))MB").neutralTag()
                    }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 10)], spacing: 10) {
                    infoTile("On Screen", display.onScreen?.name ?? (display.nothingSent ? "Nothing yet" : display.showTitle), icon: "photo.on.rectangle")
                    infoTile("Next Update", display.nextUpdate?.label.isEmpty == false ? display.nextUpdate!.label : (display.pushLands.isEmpty ? "—" : display.pushLands), icon: "clock")
                    infoTile("Refreshes Today", "\(display.refreshesToday)", icon: "arrow.clockwise")
                    if let pause = display.pause {
                        infoTile("Quiet Hours", pause.label, icon: "moon.zzz")
                    }
                    if let pct = battery?.latestPercent {
                        let mvStr = battery?.latestMillivolts.map { " · \($0)mV" } ?? ""
                        infoTile("Battery", "\(Int(pct.rounded()))%\(mvStr)", icon: "battery.75")
                    }
                    if let age = display.onScreen?.ageLabel, !age.isEmpty {
                        infoTile("Last Frame", age, icon: "checkmark.circle")
                    }
                    infoTile(
                        "Last Heartbeat",
                        hb.ageShort.map { "\($0) ago" } ?? (hb.health == .offline ? "None" : "Active"),
                        icon: hb.isWarning ? "exclamationmark.triangle.fill" : "waveform.path.ecg",
                        accent: hb.isWarning ? hbColor : nil
                    )
                    if let fwInfo = appState.firmwareStatus(for: display) {
                        let fwLabel: String = {
                            if fwInfo.updateAvailable {
                                return fwInfo.displayInstalled.isEmpty
                                    ? "\(fwInfo.displayAvailable) available"
                                    : "\(fwInfo.displayInstalled) → \(fwInfo.displayAvailable)"
                            }
                            if !fwInfo.displayInstalled.isEmpty { return "\(fwInfo.displayInstalled) (up to date)" }
                            if fwInfo.status == "usb" { return "USB update only" }
                            return "Not reported"
                        }()
                        infoTile(
                            "Firmware",
                            fwLabel,
                            icon: fwInfo.updateAvailable ? "arrow.down.circle.fill" : "cpu",
                            accent: fwInfo.updateAvailable ? StudioPalette.inkInterval : nil
                        )
                    }
                }

                if let fwInfo = appState.firmwareStatus(for: display), fwInfo.updateAvailable {
                    HStack(spacing: 9) {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundStyle(StudioPalette.inkInterval)
                        Text(fwInfo.displayInstalled.isEmpty
                             ? "Firmware \(fwInfo.displayAvailable) is available for \(display.name)."
                             : "New firmware available: \(fwInfo.displayAvailable) (installed: \(fwInfo.displayInstalled)).")
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        if let urlStr = fwInfo.releaseURL, let url = URL(string: urlStr) {
                            Link("Release Notes", destination: url)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(StudioPalette.inkInterval.opacity(0.11)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(StudioPalette.inkInterval.opacity(0.35), lineWidth: 0.9))
                }

                if hb.isWarning {
                    HStack(spacing: 9) {
                        Image(systemName: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle.fill")
                            .foregroundStyle(hbColor)
                        Text(hb.detail)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(hbColor.opacity(0.11)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(hbColor.opacity(0.35), lineWidth: 0.9))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .studioCard(cornerRadius: 18)
    }

    private func syncColor(for kind: SyncStateKind) -> Color {
        switch kind {
        case .inSync: StudioPalette.inkLive
        case .queued: StudioPalette.inkCycle
        case .manualOverride: StudioPalette.inkManual
        case .held: StudioPalette.inkInterval
        }
    }

    private func syncIcon(for kind: SyncStateKind) -> String {
        switch kind {
        case .inSync: "checkmark.circle.fill"
        case .queued: "clock.arrow.circlepath"
        case .manualOverride: "hand.tap.fill"
        case .held: "pause.circle.fill"
        }
    }

    private func infoTile(_ title: String, _ value: String, icon: String, accent: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(accent ?? .secondary)
            Text(value)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(accent ?? .primary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(accent?.opacity(0.08) ?? StudioPalette.elevatedSurface))
    }

    // MARK: - Day Timeline + 7-Day Week Overview

    private var timelineSection: some View {
        TimelineView(.everyMinute) { clock in
            let tzId = appState.viewPayload?.now.tz
            let todayIndex = TimelineMath.currentWeekdayIndex(date: clock.date, timeZoneIdentifier: tzId)
            let weekday = ((todayIndex + appState.selectedDayOffset) % 7 + 7) % 7
            let isToday = appState.selectedDayOffset == 0
            let nowMin = isToday ? TimelineMath.currentMinuteOfDay(date: clock.date, timeZoneIdentifier: tzId) : nil
            let projected = myLineups.enumerated().flatMap { idx, l in
                TimelineMath.projectedSegments(for: l, day: weekday, colorIndex: idx, nowMinute: nowMin, isToday: isToday)
            }

            timelineSectionCard(weekday: weekday, nowMin: nowMin, projected: projected)
        }
    }

    private func timelineSectionCard(weekday: Int, nowMin: Int?, projected: [TimelineSegment]) -> some View {

        return VStack(alignment: .leading, spacing: 14) {
            Text("Schedule Projection · \(TimelineMath.weekdayAbbr[weekday])")
                .font(.system(size: 14.5, weight: .semibold))

            TimelineBarView(
                segments: projected,
                pauses: display.day.pauses,
                nowMinute: nowMin,
                showHourLabels: true,
                rowHeight: 36
            ) { lineupId in
                if let draft = appState.staging.working[lineupId] {
                    appState.editingLineup = draft
                }
            }

            // 7-day strip
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { wd in
                    let daySegs = myLineups.enumerated().flatMap { idx, l in
                        TimelineMath.projectedSegments(for: l, day: wd, colorIndex: idx)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(TimelineMath.weekdayAbbr[wd])
                            .font(.system(size: 10.5, weight: wd == weekday ? .semibold : .regular))
                            .foregroundStyle(wd == weekday ? Color.accentColor : .secondary)
                        TimelineBarView(segments: daySegs, rowHeight: 14)
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(wd == weekday ? Color.accentColor.opacity(0.08) : StudioPalette.elevatedSurface.opacity(0.6))
                    )
                }
            }
        }
        .padding(18)
        .studioCard(cornerRadius: 16)
    }

    // MARK: - Battery Chart

    private func batteryChartSection(_ battery: BatterySeriesResponse) -> some View {
        let validPoints = battery.series.filter { $0.pct != nil }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Battery Telemetry")
                    .font(.system(size: 14.5, weight: .semibold))
                if appState.isRefreshingBatteries {
                    ProgressView().controlSize(.mini)
                }
                if let hovered = hoveredBatteryPoint, let pct = hovered.pct {
                    let mvText = hovered.mv.map { " · \($0) mV" } ?? ""
                    Text("\(Int(pct.rounded()))%\(mvText) · \(hovered.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))")
                        .inkBadge(color: StudioPalette.inkLive, filled: true)
                        .transition(.opacity)
                }
                Spacer()
                if battery.prediction?.isCharging == true {
                    Label("Charging", systemImage: "bolt.fill")
                        .inkBadge(color: StudioPalette.inkLive)
                } else if let days = battery.prediction?.daysRemaining {
                    Text("Est. \(Int(days.rounded()))d left")
                        .inkBadge(color: days < 7 ? StudioPalette.inkError : StudioPalette.inkLive)
                }
                if let mv = battery.latestMillivolts {
                    Text("\(mv) mV")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Picker("Range", selection: Binding(
                    get: { appState.batteryWindow },
                    set: { newWindow in
                        Task { await appState.setBatteryWindow(newWindow, deviceId: display.id) }
                    }
                )) {
                    ForEach(BatteryWindow.allCases) { w in
                        Text(w.label).tag(w)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 210)
            }

            Chart {
                ForEach(validPoints) { pt in
                    AreaMark(
                        x: .value("Time", pt.date),
                        y: .value("Battery %", pt.pct ?? 0)
                    )
                    .foregroundStyle(StudioPalette.inkLive.opacity(0.18).gradient)

                    LineMark(
                        x: .value("Time", pt.date),
                        y: .value("Battery %", pt.pct ?? 0)
                    )
                    .foregroundStyle(StudioPalette.inkLive)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                    .interpolationMethod(.catmullRom)
                }

                if let hovered = hoveredBatteryPoint, let pct = hovered.pct {
                    RuleMark(x: .value("Hovered", hovered.date))
                        .foregroundStyle(Color.primary.opacity(0.32))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))

                    PointMark(
                        x: .value("Hovered", hovered.date),
                        y: .value("Battery %", pct)
                    )
                    .foregroundStyle(StudioPalette.inkLive)
                    .symbolSize(75)
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxisLabel("%")
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                guard let plotFrame = proxy.plotFrame else { return }
                                let xInPlot = location.x - geo[plotFrame].origin.x
                                guard xInPlot >= 0, xInPlot <= geo[plotFrame].width,
                                      let hoveredDate = proxy.value(atX: xInPlot, as: Date.self),
                                      !validPoints.isEmpty else {
                                    hoveredBatteryPoint = nil
                                    return
                                }
                                let closest = validPoints.min {
                                    abs($0.date.timeIntervalSince(hoveredDate)) < abs($1.date.timeIntervalSince(hoveredDate))
                                }
                                if hoveredBatteryPoint?.tMs != closest?.tMs {
                                    hoveredBatteryPoint = closest
                                }
                            case .ended:
                                hoveredBatteryPoint = nil
                            }
                        }
                }
            }
            .frame(height: 165)
        }
        .padding(18)
        .studioCard(cornerRadius: 16)
    }

    // MARK: - Display Lineups

    private var lineupsSection: some View {
        let sortKey = myLineups.map { "\($0.id):\($0.enabled)" }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Assigned Lineups (\(myLineups.count))")
                    .font(.system(size: 14.5, weight: .semibold))
                Spacer()
            }

            if myLineups.isEmpty {
                ContentUnavailableView(
                    "No Lineups Assigned",
                    systemImage: "calendar.badge.plus",
                    description: Text("Create a daily push, interval, rotation, or touch deck for \(display.name).")
                )
                .frame(height: 180)
            } else {
                ForEach(myLineups) { lineup in
                    LineupRowCard(lineup: lineup)
                }
            }
        }
        .animation(StudioMotion.snappy, value: sortKey)
    }
}
