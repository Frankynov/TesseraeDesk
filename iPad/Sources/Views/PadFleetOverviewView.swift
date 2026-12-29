import SwiftUI

private struct SelectedSliceBanner: Equatable {
    let lineupId: String
    let text: String
}

public struct PadFleetOverviewView: View {
    @Environment(PadAppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var expandedDisplayIds: Set<String> = []
    @State private var selectedSlice: SelectedSliceBanner?
    @State private var showStagedProjection = true

    private var isCompact: Bool { sizeClass == .compact }

    public init() {}

    public var body: some View {
        GeometryReader { outer in
            let wideSchedule = outer.size.width >= 820
            ScrollView {
                VStack(alignment: .leading, spacing: isCompact ? 14 : 20) {
                    heroMetricsGrid
                    conflictBannerIfNeeded
                    fleetScheduleCard(wideLayout: wideSchedule)
                    displayCardsSection
                }
                .padding(outer.size.width >= 760 ? 22 : (isCompact ? 14 : 16))
            }
            .refreshable {
                await appState.refreshAll(keepLocalChanges: true)
            }
        }
    }

    // MARK: - Hero Metrics

    private var heroMetricsGrid: some View {
        let onlineCount = appState.displays.filter(\.isOnline).count
        let staleCount = appState.displays.filter { appState.heartbeatStatus(for: $0).isWarning }.count
        let activeLineups = appState.allLineups.filter(\.enabled).count
        let pausedLineups = appState.allLineups.filter { !$0.enabled }.count
        let totalRefreshes = appState.displays.reduce(0) { $0 + $1.refreshesToday }
        let ruleCount = appState.allLineups.reduce(0) { $0 + $1.totalConditionCount }
        let cols = isCompact
            ? [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
            : [GridItem(.adaptive(minimum: 145, maximum: 260), spacing: 10)]

        return LazyVGrid(columns: cols, spacing: isCompact ? 8 : 10) {
            metricCard(
                title: "Panels Online",
                value: "\(onlineCount)/\(appState.displays.count)",
                sub: staleCount > 0 ? "\(staleCount) stale" : nil,
                icon: "display.2",
                color: staleCount > 0 ? StudioPalette.inkInterval : nil
            )
            metricCard(title: "Active Lineups", value: "\(activeLineups)", sub: "\(pausedLineups) paused", icon: "calendar.day.timeline.left")
            metricCard(title: "Refreshes Today", value: "\(totalRefreshes)", sub: isCompact ? nil : "across fleet", icon: "arrow.2.squarepath")
            metricCard(title: "Condition Rules", value: "\(ruleCount)", sub: ruleCount == 0 ? "none yet" : "active", icon: "checklist")
            if appState.staging.pendingCount > 0 {
                metricCard(title: "Staged Changes", value: "\(appState.staging.pendingCount)", sub: "tap Deploy", icon: "paperplane", color: StudioPalette.inkPending, highlight: true)
            }
        }
    }

    private func metricCard(title: String, value: String, sub: String? = nil, icon: String, color: Color? = nil, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: isCompact ? 3 : 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 12 : 13, weight: .medium))
                    .foregroundStyle(color ?? .secondary)
                Spacer()
                if let sub {
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundStyle(color ?? .secondary)
                        .lineLimit(1)
                }
            }
            Text(value)
                .font(.system(size: isCompact ? 20 : 24, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: isCompact ? 11 : 12))
                .foregroundStyle(.secondary)
        }
        .padding(isCompact ? 11 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .studioCard(cornerRadius: 12, tint: color, isPending: highlight)
    }

    // MARK: - Conflict Banner

    @ViewBuilder
    private var conflictBannerIfNeeded: some View {
        let issues = appState.validationIssues
        if !issues.isEmpty {
            let errs = issues.filter { $0.severity == .error }.count
            let warns = issues.count - errs
            HStack(spacing: 12) {
                Image(systemName: errs > 0 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(errs > 0 ? StudioPalette.inkError : StudioPalette.inkInterval)
                VStack(alignment: .leading, spacing: 2) {
                    Text(errs > 0 ? "\(errs) conflict(s) & \(warns) warning(s)" : "\(warns) schedule warning(s)")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(issues.first?.detail ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Button("Review") { appState.showDeploySheet = true }
                    .buttonStyle(.bordered)
            }
            .padding(14)
            .studioCard(cornerRadius: 14, tint: errs > 0 ? StudioPalette.inkError : StudioPalette.inkInterval)
        }
    }

    // MARK: - Adaptive Fleet Schedule (Wide Landscape Table vs Stacked Portrait Cards)

    private func fleetScheduleCard(wideLayout: Bool) -> some View {
        TimelineView(.everyMinute) { clock in
            fleetScheduleCardContent(wideLayout: wideLayout, nowDate: clock.date)
        }
    }

    private func fleetScheduleCardContent(wideLayout: Bool, nowDate: Date) -> some View {
        let tzId = appState.viewPayload?.now.tz
        let todayIndex = TimelineMath.currentWeekdayIndex(date: nowDate, timeZoneIdentifier: tzId)
        let weekday = ((todayIndex + appState.selectedDayOffset) % 7 + 7) % 7
        let isToday = appState.selectedDayOffset == 0
        let nowMin = isToday ? TimelineMath.currentMinuteOfDay(date: nowDate, timeZoneIdentifier: tzId) : nil
        let displayColW: CGFloat = 152
        let nextColW: CGFloat = 166
        let colGap: CGFloat = 12

        return VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    scheduleHeaderText
                    Spacer()
                    dayPickerPills
                }
                VStack(alignment: .leading, spacing: 10) {
                    scheduleHeaderText
                    dayPickerPills
                }
            }

            if let sel = selectedSlice {
                HStack(spacing: 10) {
                    Image(systemName: "clock.badge.checkmark")
                        .foregroundStyle(StudioPalette.inkCycle)
                    Text(sel.text)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .lineLimit(2)
                    Spacer()
                    Button("Edit") {
                        if let target = appState.staging.working[sel.lineupId] ?? appState.staging.baseline[sel.lineupId] {
                            appState.editingLineup = target
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button {
                        selectedSlice = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.inkCycle.opacity(0.10)))
            }

            if appState.staging.hasPendingChanges {
                stagedComparisonBanner
            }

            if wideLayout {
                // Landscape: full 3-column table with one continuous Now playhead
                HStack(spacing: colGap) {
                    Text("DISPLAY")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(width: displayColW, alignment: .leading)
                    axisBar(nowMin: nowMin)
                    Text("NEXT CHANGE")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(width: nextColW, alignment: .leading)
                }
                .padding(.horizontal, 10)

                VStack(spacing: 0) {
                    ForEach(Array(appState.displays.enumerated()), id: \.element.id) { idx, display in
                        scheduleRowWide(display: display, weekday: weekday, isToday: isToday, nowMin: nowMin, displayColW: displayColW, nextColW: nextColW, colGap: colGap)
                        if idx < appState.displays.count - 1 { Divider() }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(StudioPalette.cardSurface))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(StudioPalette.hairline, lineWidth: 0.75))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                // Compact / Portrait: clean divider-separated rows with uncluttered 24h bar below each display header
                VStack(spacing: 0) {
                    axisBar(nowMin: nowMin)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)
                        .padding(.bottom, 6)

                    Divider()

                    ForEach(Array(appState.displays.enumerated()), id: \.element.id) { idx, display in
                        scheduleCardCompact(display: display, weekday: weekday, isToday: isToday, nowMin: nowMin)
                        if idx < appState.displays.count - 1 { Divider() }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(StudioPalette.cardSurface))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(StudioPalette.hairline, lineWidth: 0.75))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if hasAnyStackedLanes(weekday: weekday) {
                FlowLayout(spacing: 14) {
                    legendSwatch(color: StudioPalette.inkCycle.opacity(0.75), label: "Active winner")
                    legendHatchedSwatch(label: "Yields to higher priority")
                    legendSwatch(color: StudioPalette.inkError.opacity(0.7), label: "Equal-priority clash")
                    legendQuietSwatch(label: "Quiet hours")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 16)
    }

    private var scheduleHeaderText: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text("Fleet Schedule")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                if appState.isRefreshing {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Syncing…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(StudioPalette.elevatedSurface))
                }
            }
            Text("Tap any slice to inspect or edit. Tap a display row to expand steps.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var dayPickerPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { offset in
                    let wd = (TimelineMath.currentWeekdayIndex(timeZoneIdentifier: appState.viewPayload?.now.tz) + offset) % 7
                    let label = offset == 0 ? "Today" : (offset == 1 ? "Tmrw" : TimelineMath.weekdayAbbr[wd])
                    Button {
                        Task { await appState.selectDayOffset(offset) }
                    } label: {
                        Text(label)
                            .font(.system(size: 12.5, weight: appState.selectedDayOffset == offset ? .bold : .medium, design: .rounded))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(appState.selectedDayOffset == offset ? StudioPalette.inkCycle : StudioPalette.elevatedSurface))
                            .foregroundStyle(appState.selectedDayOffset == offset ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var stagedComparisonBanner: some View {
        let count = appState.staging.pendingCount
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Image(systemName: showStagedProjection ? "eye.fill" : "antenna.radiowaves.left.and.right")
                    .foregroundStyle(showStagedProjection ? StudioPalette.inkPending : StudioPalette.inkCycle)
                Text(showStagedProjection
                     ? "Previewing \(count) staged change\(count == 1 ? "" : "s") — not live yet."
                     : "Showing live Tesserae schedule (\(count) staged hidden).")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Picker("Version", selection: $showStagedProjection) {
                    Text("Live").tag(false)
                    Text("After Deploy").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
                Button("Review…") { appState.showDeploySheet = true }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(showStagedProjection
                     ? "Previewing \(count) staged change\(count == 1 ? "" : "s") — not live yet."
                     : "Showing live Tesserae schedule (\(count) staged hidden).")
                    .font(.system(size: 12, weight: .medium))
                HStack {
                    Picker("Version", selection: $showStagedProjection) {
                        Text("Live").tag(false)
                        Text("After Deploy").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Button("Review…") { appState.showDeploySheet = true }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 11).fill((showStagedProjection ? StudioPalette.inkPending : StudioPalette.inkCycle).opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder((showStagedProjection ? StudioPalette.inkPending : StudioPalette.inkCycle).opacity(0.32), lineWidth: 0.9))
    }

    private func axisBar(nowMin: Int?) -> some View {
        let ticks = isCompact ? [0, 6, 12, 18, 24] : [0, 4, 8, 12, 16, 20, 24]
        return GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                HStack {
                    ForEach(ticks, id: \.self) { hour in
                        Text(String(format: "%02d", hour))
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                        if hour < 24 { Spacer(minLength: 0) }
                    }
                }
                if let nowMin {
                    let x = geo.size.width * CGFloat(nowMin) / 1440.0
                    Text(TimelineMath.formatHHMM(nowMin))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(StudioPalette.inkError))
                        .position(x: min(max(24, x), max(24, geo.size.width - 24)), y: 8)
                }
            }
        }
        .frame(height: 32)
    }

    private func scheduleRowWide(
        display: DisplayView, weekday: Int, isToday: Bool, nowMin: Int?,
        displayColW: CGFloat, nextColW: CGFloat, colGap: CGFloat
    ) -> some View {
        let isExpanded = expandedDisplayIds.contains(display.id)
        let includeStaged = appState.staging.hasPendingChanges && showStagedProjection
        let activeLineups = appState.staging.lineups(forDisplay: display.id, includeStaged: includeStaged)
        let lanes = TimelineMath.buildScheduleLanes(for: activeLineups, day: weekday, nowMinute: nowMin, isToday: isToday)
        let isStacked = lanes.count > 1
        let anyConflict = lanes.contains(where: \.hasConflict)
        let pauseSegments = TimelineMath.quietHoursSegments(for: display.pause, on: weekday)
        let nextInfo = nextChangeSummary(for: display, activeLineups: activeLineups)

        return VStack(spacing: 0) {
            HStack(alignment: isStacked ? .top : .center, spacing: colGap) {
                Button {
                    toggleExpand(display.id)
                } label: {
                    displayLabel(display: display, laneCount: lanes.count, anyConflict: anyConflict)
                        .frame(width: displayColW, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                laneTracksView(display: display, lanes: lanes, pauseSegments: pauseSegments, fallbackLineup: activeLineups.first(where: \.enabled))

                Button {
                    toggleExpand(display.id)
                } label: {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text(nextInfo.time)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(lanes.isEmpty ? .secondary : .primary)
                                if let inLabel = display.nextUpdate?.inLabel, !inLabel.isEmpty, !lanes.isEmpty {
                                    Text(inLabel).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                                }
                            }
                            Text(nextInfo.sub)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                    .frame(width: nextColW, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(StudioPalette.cardSurface)
            .overlay {
                if let nowMin {
                    HStack(spacing: colGap) {
                        Color.clear.frame(width: displayColW)
                        GeometryReader { geo in
                            Rectangle()
                                .fill(StudioPalette.inkError.opacity(0.85))
                                .frame(width: 1.6)
                                .offset(x: geo.size.width * CGFloat(nowMin) / 1440.0 - 0.8)
                        }
                        Color.clear.frame(width: nextColW)
                    }
                    .padding(.horizontal, 10)
                    .allowsHitTesting(false)
                }
            }
            .zIndex(1)

            if isExpanded {
                expandedRowDetail(display: display, lineups: activeLineups, weekday: weekday, nowMin: nowMin)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .zIndex(0)
            }
        }
        .clipped()
    }

    private func scheduleCardCompact(display: DisplayView, weekday: Int, isToday: Bool, nowMin: Int?) -> some View {
        let isExpanded = expandedDisplayIds.contains(display.id)
        let includeStaged = appState.staging.hasPendingChanges && showStagedProjection
        let activeLineups = appState.staging.lineups(forDisplay: display.id, includeStaged: includeStaged)
        let lanes = TimelineMath.buildScheduleLanes(for: activeLineups, day: weekday, nowMinute: nowMin, isToday: isToday)
        let anyConflict = lanes.contains(where: \.hasConflict)
        let pauseSegments = TimelineMath.quietHoursSegments(for: display.pause, on: weekday)
        let nextInfo = nextChangeSummary(for: display, activeLineups: activeLineups)
        let subtitleLine: String = {
            if let primary = lanes.first?.lineup {
                return lineupPillLabel(for: primary)
            }
            if activeLineups.isEmpty {
                return display.pause.map { "Paused · Sleep \($0.label)" } ?? "Paused"
            }
            return display.onScreen?.name ?? display.sizeLabel
        }()

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Button {
                    toggleExpand(display.id)
                } label: {
                    HStack(alignment: .center, spacing: 8) {
                        Circle()
                            .fill(StudioPalette.colorForStatus(display.link.state))
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(display.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .lineLimit(1)
                                if lanes.count > 1 {
                                    Text("\(lanes.count) lanes")
                                        .inkBadge(color: anyConflict ? StudioPalette.inkError : StudioPalette.inkInterval)
                                }
                            }
                            Text(subtitleLine)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(nextInfo.time)
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(lanes.isEmpty ? .secondary : .primary)
                            if let inLabel = display.nextUpdate?.inLabel, !inLabel.isEmpty, !lanes.isEmpty {
                                Text(inLabel)
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ZStack {
                    laneTracksView(
                        display: display,
                        lanes: lanes,
                        pauseSegments: pauseSegments,
                        fallbackLineup: activeLineups.first(where: \.enabled),
                        hideCenterPill: true,
                        compactHeight: true
                    )
                    if let nowMin {
                        GeometryReader { geo in
                            Rectangle()
                                .fill(StudioPalette.inkError.opacity(0.85))
                                .frame(width: 1.6)
                                .offset(x: geo.size.width * CGFloat(nowMin) / 1440.0 - 0.8)
                        }
                        .allowsHitTesting(false)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(StudioPalette.cardSurface)
            .zIndex(1)

            if isExpanded {
                expandedRowDetail(display: display, lineups: activeLineups, weekday: weekday, nowMin: nowMin)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .zIndex(0)
            }
        }
        .clipped()
    }

    private func displayLabel(display: DisplayView, laneCount: Int, anyConflict: Bool) -> some View {
        let hasPending = appState.stagedChanges.contains { $0.deviceIds.contains(display.id) }
        return HStack(spacing: 8) {
            Circle().fill(StudioPalette.colorForStatus(display.link.state)).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(display.name).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                    if hasPending { Circle().fill(StudioPalette.inkPending).frame(width: 6, height: 6) }
                    if laneCount > 1 {
                        Text("\(laneCount) lanes").inkBadge(color: anyConflict ? StudioPalette.inkError : StudioPalette.inkInterval)
                    }
                }
                Text(display.onScreen?.name ?? display.sizeLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func laneTracksView(
        display: DisplayView,
        lanes: [ScheduleLane],
        pauseSegments: [PauseSegment],
        fallbackLineup: EditableLineup?,
        hideCenterPill: Bool = false,
        compactHeight: Bool = false
    ) -> some View {
        if lanes.count > 1 {
            VStack(spacing: compactHeight ? 3 : 5) {
                ForEach(Array(lanes.enumerated()), id: \.element.id) { idx, lane in
                    cadenceCanvas(display: display, slices: lane.slices, pauseSegments: pauseSegments, primaryLineup: lane.lineup, laneIndex: idx, preemptions: lane.preemptions, showPriorityBadge: true, rowHasConflict: lane.hasConflict, hideCenterPill: hideCenterPill)
                        .frame(height: compactHeight ? 18 : 30)
                }
            }
        } else {
            cadenceCanvas(display: display, slices: lanes.first?.slices ?? [], pauseSegments: pauseSegments, primaryLineup: lanes.first?.lineup ?? fallbackLineup, laneIndex: 0, preemptions: [], showPriorityBadge: false, rowHasConflict: false, hideCenterPill: hideCenterPill)
                .frame(height: compactHeight ? 22 : 34)
        }
    }

    private func cadenceCanvas(
        display: DisplayView, slices: [ScheduleSlice], pauseSegments: [PauseSegment],
        primaryLineup: EditableLineup?, laneIndex: Int, preemptions: [PreemptionWindow],
        showPriorityBadge: Bool, rowHasConflict: Bool, hideCenterPill: Bool = false
    ) -> some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let height = geo.size.height

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(StudioPalette.paperBackground.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(rowHasConflict ? StudioPalette.inkError.opacity(0.55) : StudioPalette.hairline, lineWidth: rowHasConflict ? 1.1 : 0.7)
                    )

                Canvas { ctx, size in
                    let w = size.width
                    let h = size.height
                    for hour in [4, 8, 12, 16, 20] {
                        let gx = w * CGFloat(hour) / 24.0
                        ctx.fill(Path(CGRect(x: gx, y: 2, width: 1, height: h - 4)), with: .color(Color.primary.opacity(hour == 12 ? 0.11 : 0.05)))
                    }
                    for slice in slices {
                        let sx = w * CGFloat(slice.startMin) / 1440.0
                        let sw = max(slice.kind == "daily" ? 7 : 2.5, w * CGFloat(slice.endMin - slice.startMin) / 1440.0)
                        let isPreempted = preemptions.contains { slice.startMin < $0.endMin && $0.startMin < slice.endMin && !$0.isConflict }
                        let color = StudioPalette.stepColor(index: slice.stepIndex + (laneIndex * 2), kind: slice.kind)
                        let baseOpacity: Double = slice.isCurrent ? 0.94 : (slice.stepIndex % 2 == 0 ? 0.56 : 0.36)
                        let opacity: Double = isPreempted ? baseOpacity * 0.28 : baseOpacity
                        ctx.fill(Path(CGRect(x: sx, y: 3, width: sw, height: h - 6)), with: .color(color.opacity(opacity)))
                        ctx.fill(Path(CGRect(x: sx + sw - 0.8, y: 3, width: 0.8, height: h - 6)), with: .color(StudioPalette.paperBackground.opacity(0.32)))
                    }
                    for prem in preemptions {
                        let sx = w * CGFloat(prem.startMin) / 1440.0
                        let sw = max(4, w * CGFloat(prem.endMin - prem.startMin) / 1440.0)
                        let rect = CGRect(x: sx, y: 2.5, width: sw, height: h - 5)
                        let tint = prem.isConflict ? StudioPalette.inkError : Color.primary
                        ctx.fill(Path(rect), with: .color((prem.isConflict ? StudioPalette.inkError : StudioPalette.paperBackground).opacity(prem.isConflict ? 0.14 : 0.26)))
                        ctx.stroke(Path(rect), with: .color(tint.opacity(prem.isConflict ? 0.65 : 0.28)), style: StrokeStyle(lineWidth: 0.9, dash: [3, 2.5]))
                    }
                    // Quiet-hours mask drawn ON TOP of slices so held windows visibly sleep
                    for pause in pauseSegments {
                        let sx = w * CGFloat(pause.startMin) / 1440.0
                        let sw = max(4, w * CGFloat(pause.endMin - pause.startMin) / 1440.0)
                        let rect = CGRect(x: sx, y: 2, width: sw, height: h - 4)
                        let shape = Path(roundedRect: rect, cornerRadius: 5)
                        ctx.fill(shape, with: .color(StudioPalette.elevatedSurface.opacity(0.92)))
                        ctx.fill(shape, with: .color(StudioPalette.inkPaused.opacity(0.10)))
                        ctx.drawLayer { layer in
                            layer.clip(to: shape)
                            var x = sx - h
                            while x < sx + sw + h {
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: h))
                                p.addLine(to: CGPoint(x: x + h, y: 0))
                                layer.stroke(p, with: .color(Color.primary.opacity(0.10)), lineWidth: 1)
                                x += 6
                            }
                        }
                        ctx.stroke(shape, with: .color(Color.primary.opacity(0.16)), lineWidth: 0.7)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { pt in
                    let minute = Int(max(0, min(1439, (pt.x / max(1, width)) * 1440.0)))
                    let quietHit = pauseSegments.first { Double(minute) >= $0.startMin && Double(minute) < $0.endMin }
                    if let hit = slices.first(where: { minute >= $0.startMin && minute < $0.endMin }) {
                        let dashName = appState.dashboardMap[hit.pageId]?.name ?? hit.pageId
                        let prem = preemptions.first { minute >= $0.startMin && minute < $0.endMin }
                        let suffix = quietHit.map { " · Held (\($0.label.isEmpty ? "quiet hours" : $0.label))" }
                            ?? prem.map { $0.isConflict ? " · ⚠ Clash P\($0.winnerPriority)" : " · Yields to P\($0.winnerPriority)" }
                            ?? ""
                        selectedSlice = SelectedSliceBanner(
                            lineupId: hit.lineupId,
                            text: "\(display.name) · \(TimelineMath.formatHHMM(hit.startMin))–\(TimelineMath.formatHHMM(hit.endMin, asEnd: true)) · \(dashName)\(suffix)"
                        )
                    } else if let quietHit {
                        selectedSlice = SelectedSliceBanner(
                            lineupId: primaryLineup?.id ?? "",
                            text: "\(display.name) · \(TimelineMath.formatHHMM(Int(quietHit.startMin)))–\(TimelineMath.formatHHMM(Int(quietHit.endMin), asEnd: true)) · Quiet hours (pushes held)"
                        )
                    } else if let primaryLineup {
                        appState.editingLineup = primaryLineup
                    }
                }

                ForEach(pauseSegments) { pause in
                    let sx = width * CGFloat(pause.startMin) / 1440.0
                    let sw = max(4, width * CGFloat(pause.endMin - pause.startMin) / 1440.0)
                    if sw > 42 {
                        Text("Sleep")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: sw, height: height - 4)
                            .offset(x: sx)
                            .allowsHitTesting(false)
                    }
                }

                if appState.isLoadingLineups && slices.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Loading schedule…").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .allowsHitTesting(false)
                } else if !hideCenterPill, let primaryLineup {
                    let pillLeadingOffset: CGFloat = {
                        if let earlySleep = pauseSegments.first(where: { $0.startMin < 360 && $0.endMin > 60 }) {
                            let sleepEndX = width * CGFloat(earlySleep.endMin) / 1440.0
                            return min(max(6, sleepEndX + 8), max(6, width - 170))
                        }
                        return 6
                    }()
                    HStack(spacing: 4) {
                        if showPriorityBadge {
                            Text("P\(primaryLineup.priority)")
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 3).fill(rowHasConflict ? StudioPalette.inkError : StudioPalette.stepColor(index: laneIndex * 2, kind: primaryLineup.resolvedKind)))
                                .foregroundStyle(.white)
                        }
                        Text(lineupPillLabel(for: primaryLineup))
                            .font(.system(size: showPriorityBadge ? 10.5 : 11, weight: .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(StudioPalette.cardSurface.opacity(0.92)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(StudioPalette.hairline, lineWidth: 0.6))
                    .padding(.leading, pillLeadingOffset)
                    .allowsHitTesting(false)
                } else if hideCenterPill && showPriorityBadge, let primaryLineup {
                    Text("P\(primaryLineup.priority)")
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 4)
                        .padding(.vertical, 0.5)
                        .background(RoundedRectangle(cornerRadius: 3).fill(rowHasConflict ? StudioPalette.inkError : StudioPalette.stepColor(index: laneIndex * 2, kind: primaryLineup.resolvedKind)))
                        .foregroundStyle(.white)
                        .padding(.leading, 4)
                        .allowsHitTesting(false)
                } else if !hideCenterPill {
                    HStack {
                        Spacer()
                        Text("Paused")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .padding(.trailing, 8)
                    }
                    .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private func expandedRowDetail(display: DisplayView, lineups: [EditableLineup], weekday: Int, nowMin: Int?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                FlowLayout(spacing: 8) {
                    Text(lineups.isEmpty
                         ? "No lineups assigned to \(display.name)."
                         : "\(lineups.count) \(lineups.count == 1 ? "lineup" : "lineups") assigned to \(display.name)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button("Open Panel") { appState.selection = .display(display.id) }
                        .buttonStyle(.bordered).controlSize(.mini)
                    if lineups.isEmpty {
                        Button("New Lineup") {
                            appState.newLineupDefaultDisplayId = display.id
                            appState.showNewLineupSheet = true
                        }
                        .buttonStyle(.bordered).controlSize(.mini)
                    }
                }

                ForEach(lineups) { lineup in
                    let activeIdx = nowMin.flatMap { TimelineMath.currentStepIndex(for: lineup, day: weekday, minute: $0) }
                    VStack(alignment: .leading, spacing: 8) {
                        FlowLayout(spacing: 8) {
                            Text(lineup.name).font(.system(size: 13, weight: .semibold))
                            Text(lineup.enabled ? lineup.kindDisplayName : "Paused")
                                .font(.system(size: 10.5, weight: .medium))
                                .padding(.horizontal, 6.5).padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4.5).fill(StudioPalette.elevatedSurface))
                                .foregroundStyle(.secondary)
                            if let change = appState.staging.changeKind(for: lineup.id) {
                                StagedBadgeView(kind: change)
                            }
                            Text("\(TimelineMath.estimatedRefreshesPerDay(for: lineup))/day")
                                .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            if !lineup.isNew {
                                Button("Push Now") { Task { await appState.pushLineupNow(id: lineup.id) } }
                                    .buttonStyle(.bordered).controlSize(.small)
                            }
                            Button("Edit") { appState.editingLineup = lineup }
                                .buttonStyle(.bordered).controlSize(.small)
                        }
                        FlowLayout(spacing: 6) {
                            ForEach(Array(lineup.steps.enumerated()), id: \.element.id) { idx, step in
                                let dashName = appState.dashboardMap[step.pageId]?.name ?? step.pageId
                                let isCurrent = activeIdx == idx && lineup.enabled
                                let color = StudioPalette.stepColor(index: idx, kind: lineup.resolvedKind)
                                HStack(spacing: 5) {
                                    Circle().fill(color).frame(width: 6.5, height: 6.5)
                                    Text("\(idx + 1). \(dashName)").font(.system(size: 11.5, weight: isCurrent ? .semibold : .regular))
                                    Text("\(step.effectiveDwell(defaultInterval: lineup.intervalMinutes))m").font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 6).fill(isCurrent ? color.opacity(0.14) : StudioPalette.elevatedSurface))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(isCurrent ? color.opacity(0.55) : StudioPalette.hairline, lineWidth: isCurrent ? 1.0 : 0.6))
                            }
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(StudioPalette.cardSurface))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .background(StudioPalette.elevatedSurface)
    }

    // MARK: - Display Cards Grid

    private var displayCardsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Panels")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Spacer()
                Text("Tap a panel for battery & previews")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 290, maximum: 440), spacing: 14)], spacing: 14) {
                ForEach(appState.displays) { display in
                    displayCard(display)
                }
            }
        }
    }

    private func displayCard(_ display: DisplayView) -> some View {
        let bat = appState.batteryByDevice[display.id]
        let pendingForDevice = appState.stagedChanges.filter { $0.deviceIds.contains(display.id) }.count
        let hb = appState.heartbeatStatus(for: display)
        let hbColor: Color = hb.health == .offline ? StudioPalette.inkError : StudioPalette.inkInterval
        let sync = appState.syncStatus(for: display)
        let syncColor: Color = switch sync.kind {
        case .inSync: StudioPalette.inkLive
        case .queued: StudioPalette.inkCycle
        case .manualOverride: StudioPalette.inkManual
        case .held: StudioPalette.inkInterval
        }

        return Button {
            appState.selection = .display(display.id)
        } label: {
            HStack(alignment: .center, spacing: 14) {
                PadAuthenticatedImage(
                    path: display.previewThumbURL ?? display.onScreen?.dashboardId.flatMap { appState.dashboardMap[$0]?.thumbUrl },
                    aspectRatio: CGFloat(display.aspectRatio),
                    placeholderTitle: display.name
                )
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(StudioPalette.bezelColor))
                .frame(width: display.isPortrait ? 68 : 104)

                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            Text(display.name).font(.system(size: 15.5, weight: .bold, design: .rounded)).lineLimit(1)
                            if pendingForDevice > 0 { Text("\(pendingForDevice) staged").inkBadge(color: StudioPalette.inkPending) }
                            Spacer()
                            if hb.isWarning {
                                Label(hb.summary, systemImage: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle.fill")
                                    .inkBadge(color: hbColor)
                            } else {
                                Text(display.link.label.isEmpty ? display.link.state.capitalized : display.link.label)
                                    .inkBadge(color: StudioPalette.colorForStatus(display.link.state))
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(display.name).font(.system(size: 15.5, weight: .bold, design: .rounded)).lineLimit(1)
                            FlowLayout(spacing: 5) {
                                if pendingForDevice > 0 { Text("\(pendingForDevice) staged").inkBadge(color: StudioPalette.inkPending) }
                                if hb.isWarning {
                                    Label(hb.summary, systemImage: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle.fill")
                                        .inkBadge(color: hbColor)
                                } else {
                                    Text(display.link.label.isEmpty ? display.link.state.capitalized : display.link.label)
                                        .inkBadge(color: StudioPalette.colorForStatus(display.link.state))
                                }
                            }
                        }
                    }
                    Text(display.onScreen?.name ?? (display.nothingSent ? "Nothing sent yet" : (display.showTitle.isEmpty ? "Idle" : display.showTitle)))
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    if sync.isActionable {
                        Label(sync.shortBadgeLabel, systemImage: sync.kind == .queued ? "clock.arrow.circlepath" : (sync.kind == .held ? "pause.circle.fill" : "hand.tap.fill"))
                            .inkBadge(color: syncColor)
                    } else if let next = display.nextUpdate, !next.label.isEmpty {
                        Label(next.label, systemImage: "clock")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    HStack(spacing: 8) {
                        GamutSwatchView(gamut: display.gamut, greyLevels: display.greyLevels)
                        Spacer()
                        if let fw = appState.firmwareStatus(for: display), fw.updateAvailable {
                            Label("FW \(fw.displayAvailable)", systemImage: "arrow.down.circle.fill")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(StudioPalette.inkInterval)
                        }
                        if let pct = bat?.latestPercent {
                            Label("\(Int(pct.rounded()))%", systemImage: pct < 20 ? "battery.25" : (pct < 60 ? "battery.50" : "battery.100"))
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(pct < 20 ? StudioPalette.inkError : .secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .studioCard(cornerRadius: 16, tint: hb.isWarning ? hbColor : nil, isHighlighted: hb.isWarning, isPending: pendingForDevice > 0)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func toggleExpand(_ id: String) {
        withAnimation(.easeInOut(duration: 0.22)) {
            if expandedDisplayIds.contains(id) { expandedDisplayIds.remove(id) } else { expandedDisplayIds.insert(id) }
        }
    }

    private func hasAnyStackedLanes(weekday: Int) -> Bool {
        let includeStaged = appState.staging.hasPendingChanges && showStagedProjection
        return appState.displays.contains { d in
            TimelineMath.buildScheduleLanes(for: appState.staging.lineups(forDisplay: d.id, includeStaged: includeStaged), day: weekday).count > 1
        }
    }

    private func nextChangeSummary(for display: DisplayView, activeLineups: [EditableLineup]) -> (time: String, sub: String) {
        if let next = display.nextUpdate, !next.atLabel.isEmpty {
            return (next.atLabel, next.name.isEmpty ? next.inLabel : "→ \(next.name)")
        }
        if appState.isLoadingLineups { return ("Loading…", "Fetching schedule") }
        let enabled = activeLineups.filter(\.enabled)
        if let first = enabled.first, first.whenMode == .at { return (first.startTime, "Daily push") }
        if enabled.isEmpty { return ("Paused", display.pause.map { "Sleep \($0.label)" } ?? "No active lineup") }
        return ("—", display.nextLine.text.isEmpty ? "Scheduled" : display.nextLine.text)
    }

    private func lineupPillLabel(for lineup: EditableLineup) -> String {
        if lineup.whenMode == .at { return "\(lineup.name) · \(lineup.startTime)" }
        let dwells = lineup.steps.map { $0.effectiveDwell(defaultInterval: lineup.intervalMinutes) }
        if lineup.steps.count > 1 {
            if Set(dwells).count == 1, let single = dwells.first { return "\(lineup.name) · \(lineup.steps.count)×\(single)m" }
            return "\(lineup.name) · \(lineup.steps.count) steps"
        }
        let lowerName = lineup.name.lowercased()
        let interval = dwells.first ?? lineup.intervalMinutes
        if lowerName.contains("every \(interval) min") || lowerName.contains("\(interval)m") {
            return lineup.name
        }
        return "\(lineup.name) · \(interval)m"
    }

    private func legendSwatch(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2.5).fill(color).frame(width: 10, height: 10)
            Text(label)
        }
    }

    private func legendHatchedSwatch(label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(StudioPalette.inkCycle.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(StudioPalette.hairline, style: StrokeStyle(lineWidth: 0.9, dash: [2, 2])))
                .frame(width: 10, height: 10)
            Text(label)
        }
    }

    private func legendQuietSwatch(label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(StudioPalette.inkPaused.opacity(0.24))
                .frame(width: 10, height: 10)
            Text(label)
        }
    }
}
