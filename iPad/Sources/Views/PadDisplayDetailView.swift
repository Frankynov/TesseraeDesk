import SwiftUI
import Charts

public struct PadDisplayDetailView: View {
    @Environment(PadAppState.self) private var appState
    public let display: DisplayView
    @State private var selectedBatteryPoint: BatteryPoint?
    @State private var isResuming = false

    public init(display: DisplayView) {
        self.display = display
    }

    private var myLineups: [EditableLineup] { appState.lineups(forDisplay: display.id) }
    private var hw: DeviceHardwareInfo? { appState.hardwareInfoByDevice[display.id] }
    private var battery: BatterySeriesResponse? { appState.batteryByDevice[display.id] }

    public var body: some View {
        GeometryReader { geo in
            let isWide = geo.size.width >= 760
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heroSection(isWide: isWide)
                    timelineSection
                    if let battery, !battery.series.isEmpty {
                        batteryChartSection(battery)
                    }
                    lineupsSection
                }
                .padding(isWide ? 22 : 16)
            }
            .refreshable {
                await appState.refreshViewOnly()
                await appState.refreshBattery(for: display.id, hours: appState.batteryWindow.rawValue)
            }
        }
    }

    private func heroSection(isWide: Bool) -> some View {
        Group {
            if isWide {
                HStack(alignment: .top, spacing: 22) {
                    bezelPreview(width: display.isPortrait ? 186 : 264)
                    heroMetaColumn
                }
            } else {
                VStack(alignment: .center, spacing: 18) {
                    bezelPreview(width: display.isPortrait ? 180 : 280)
                    heroMetaColumn
                }
            }
        }
        .padding(18)
        .studioCard(cornerRadius: 18)
    }

    private func bezelPreview(width: CGFloat) -> some View {
        VStack(spacing: 8) {
            PadAuthenticatedImage(
                path: display.previewThumbURL,
                aspectRatio: CGFloat(display.aspectRatio),
                placeholderTitle: display.onScreen?.name ?? display.name
            )
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(StudioPalette.bezelColor)
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            )
            .frame(width: width)
            Text("\(display.sizeLabel) · \(display.isPortrait ? "Portrait" : "Landscape")")
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    private var heroMetaColumn: some View {
        let hb = appState.heartbeatStatus(for: display)
        let hbColor: Color = hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval
        let sync = appState.syncStatus(for: display)
        let syncColor = syncColor(for: sync.kind)
        let syncIcon = syncIcon(for: sync.kind)

        return VStack(alignment: .leading, spacing: 14) {
            FlowLayout(spacing: 10) {
                Text(display.name).font(.system(size: 24, weight: .bold, design: .rounded))
                Text(hb.isWarning ? hb.summary : (display.link.label.isEmpty ? display.link.state.capitalized : display.link.label))
                    .inkBadge(color: hb.isWarning ? hbColor : StudioPalette.colorForStatus(display.link.state), filled: true)
                if sync.isActionable {
                    Label(sync.badgeLabel, systemImage: syncIcon)
                        .inkBadge(color: syncColor)
                }
            }

            if sync.isActionable {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: syncIcon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(syncColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sync.headline)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(sync.detail)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if sync.canResumeNow {
                        Button {
                            guard !isResuming else { return }
                            isResuming = true
                            Task {
                                defer { isResuming = false }
                                await appState.resumeLineup(for: display)
                            }
                        } label: {
                            HStack {
                                if isResuming {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "play.fill")
                                }
                                Text("Resume Lineup Now")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(syncColor)
                        .disabled(isResuming)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(syncColor.opacity(0.095)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(syncColor.opacity(0.32), lineWidth: 0.9))
            }

            if hb.isWarning {
                HStack(spacing: 9) {
                    Image(systemName: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle.fill")
                        .foregroundStyle(hbColor)
                    Text(hb.detail)
                        .font(.system(size: 12.5, weight: .medium))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(hbColor.opacity(0.11)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(hbColor.opacity(0.35), lineWidth: 0.9))
            }

            FlowLayout(spacing: 8) {
                GamutSwatchView(gamut: display.gamut, greyLevels: display.greyLevels)
                let fwInfo = appState.firmwareStatus(for: display)
                if let fwInfo, !fwInfo.displayInstalled.isEmpty {
                    if fwInfo.updateAvailable {
                        Text("FW \(fwInfo.displayInstalled) → \(fwInfo.displayAvailable)").inkBadge(color: StudioPalette.inkInterval)
                    } else {
                        Text("FW \(fwInfo.displayInstalled)").inkBadge(color: StudioPalette.inkLive)
                    }
                } else if let fw = hw?.firmwareVersion {
                    Text("FW \(DeviceFirmwareStatus.formatVersion(fw))").inkBadge(color: StudioPalette.inkPaused)
                }
                if hw?.touch == true { Text("Touch").inkBadge(color: StudioPalette.inkManual) }
                if let ov = hw?.overlay { Text("Overlay v\(ov.schema)").inkBadge(color: StudioPalette.inkCycle) }
                if let cache = hw?.deckCache { Text("SD \(cache.capacityBytes / (1024 * 1024))MB").inkBadge(color: StudioPalette.inkLive) }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                infoTile("On Screen", display.onScreen?.name ?? (display.nothingSent ? "Nothing yet" : display.showTitle), icon: "photo.on.rectangle")
                infoTile("Next Update", display.nextUpdate?.label.isEmpty == false ? display.nextUpdate!.label : (display.pushLands.isEmpty ? "—" : display.pushLands), icon: "clock")
                infoTile("Refreshes Today", "\(display.refreshesToday)", icon: "arrow.clockwise")
                if let pause = display.pause { infoTile("Quiet Hours", pause.label, icon: "moon.zzz") }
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
                        if !fwInfo.displayInstalled.isEmpty { return "\(fwInfo.displayInstalled) (latest)" }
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
                         ? "Firmware \(fwInfo.displayAvailable) is available."
                         : "New firmware available: \(fwInfo.displayAvailable) (installed: \(fwInfo.displayInstalled)).")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    if let urlStr = fwInfo.releaseURL, let url = URL(string: urlStr) {
                        Link("Notes", destination: url)
                            .font(.system(size: 12, weight: .semibold))
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.inkInterval.opacity(0.11)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudioPalette.inkInterval.opacity(0.35), lineWidth: 0.9))
            }

            FlowLayout(spacing: 10) {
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
                        .fontWeight(.medium)
                }
                .buttonStyle(.bordered)

                Button {
                    appState.newLineupDefaultDisplayId = display.id
                    appState.showNewLineupSheet = true
                } label: {
                    Label("New Lineup for \(display.name)", systemImage: "plus")
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .tint(StudioPalette.inkCycle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            Label(title, systemImage: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(accent ?? .secondary)
            Text(value).font(.system(size: 13.5, weight: .semibold, design: .rounded)).foregroundStyle(accent ?? .primary).lineLimit(1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(accent?.opacity(0.10) ?? StudioPalette.elevatedSurface))
    }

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
                .font(.system(size: 16, weight: .bold, design: .rounded))

            PadTimelineBarView(segments: projected, pauses: display.day.pauses, nowMinute: nowMin, showHourLabels: true, rowHeight: 38) { lineupId in
                if let draft = appState.staging.working[lineupId] { appState.editingLineup = draft }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<7, id: \.self) { wd in
                        let daySegs = myLineups.enumerated().flatMap { idx, l in
                            TimelineMath.projectedSegments(for: l, day: wd, colorIndex: idx)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(TimelineMath.weekdayAbbr[wd])
                                .font(.system(size: 11, weight: wd == weekday ? .bold : .medium, design: .rounded))
                                .foregroundStyle(wd == weekday ? StudioPalette.inkCycle : .secondary)
                            PadTimelineBarView(segments: daySegs, rowHeight: 16)
                        }
                        .frame(width: 96)
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 9).fill(wd == weekday ? StudioPalette.inkCycle.opacity(0.09) : StudioPalette.elevatedSurface.opacity(0.6)))
                    }
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 16)
    }

    private func batteryChartSection(_ battery: BatterySeriesResponse) -> some View {
        let validPoints = battery.series.filter { $0.pct != nil }

        return VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    batteryHeader(battery)
                    Spacer()
                    batteryRangePicker
                }
                VStack(alignment: .leading, spacing: 10) {
                    batteryHeader(battery)
                    batteryRangePicker
                }
            }

            if let sel = selectedBatteryPoint, let pct = sel.pct {
                let mvText = sel.mv.map { " · \($0) mV" } ?? ""
                Text("\(Int(pct.rounded()))%\(mvText) · \(sel.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))")
                    .inkBadge(color: StudioPalette.inkLive, filled: true)
            } else {
                Text("Touch & drag across the chart to inspect any reading.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
            }

            Chart {
                ForEach(validPoints) { pt in
                    AreaMark(x: .value("Time", pt.date), y: .value("Battery %", pt.pct ?? 0))
                        .foregroundStyle(StudioPalette.inkLive.opacity(0.18).gradient)
                    LineMark(x: .value("Time", pt.date), y: .value("Battery %", pt.pct ?? 0))
                        .foregroundStyle(StudioPalette.inkLive)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .interpolationMethod(.catmullRom)
                }
                if let sel = selectedBatteryPoint, let pct = sel.pct {
                    RuleMark(x: .value("Selected", sel.date))
                        .foregroundStyle(Color.primary.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    PointMark(x: .value("Selected", sel.date), y: .value("Battery %", pct))
                        .foregroundStyle(StudioPalette.inkLive)
                        .symbolSize(90)
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxisLabel("%")
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    guard let plotFrame = proxy.plotFrame else { return }
                                    let xInPlot = val.location.x - geo[plotFrame].origin.x
                                    guard xInPlot >= 0, xInPlot <= geo[plotFrame].width,
                                          let date = proxy.value(atX: xInPlot, as: Date.self),
                                          !validPoints.isEmpty else { return }
                                    selectedBatteryPoint = validPoints.min {
                                        abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                                    }
                                }
                                .onEnded { _ in
                                    selectedBatteryPoint = nil
                                }
                        )
                }
            }
            .frame(height: 190)
        }
        .padding(16)
        .studioCard(cornerRadius: 16)
    }

    private func batteryHeader(_ battery: BatterySeriesResponse) -> some View {
        HStack(spacing: 8) {
            Text("Battery Telemetry").font(.system(size: 16, weight: .bold, design: .rounded))
            if appState.isRefreshingBatteries { ProgressView().controlSize(.mini) }
            if battery.prediction?.isCharging == true {
                Label("Charging", systemImage: "bolt.fill").inkBadge(color: StudioPalette.inkLive)
            } else if let days = battery.prediction?.daysRemaining {
                Text("Est. \(Int(days.rounded()))d").inkBadge(color: days < 7 ? StudioPalette.inkError : StudioPalette.inkLive)
            }
            if let mv = battery.latestMillivolts {
                Text("\(mv) mV").font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
    }

    private var batteryRangePicker: some View {
        Picker("Range", selection: Binding(
            get: { appState.batteryWindow },
            set: { w in Task { await appState.setBatteryWindow(w, deviceId: display.id) } }
        )) {
            ForEach(BatteryWindow.allCases) { w in Text(w.label).tag(w) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 320)
    }

    private var lineupsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Assigned Lineups (\(myLineups.count))")
                .font(.system(size: 16, weight: .bold, design: .rounded))
            if myLineups.isEmpty {
                ContentUnavailableView("No Lineups Assigned", systemImage: "calendar.badge.plus", description: Text("Create a lineup for \(display.name)."))
                    .frame(height: 160)
                    .studioCard(cornerRadius: 14)
            } else {
                ForEach(myLineups) { lineup in
                    PadLineupRowCard(lineup: lineup)
                }
            }
        }
        .animation(StudioMotion.snappy, value: myLineups.map { "\($0.id):\($0.enabled)" })
    }
}
