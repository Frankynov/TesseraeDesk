import SwiftUI
import TesseraeCore

public struct FleetOverviewView: View {
    @Environment(AppState.self) private var appState
    @State private var expandedDisplayIds: Set<String> = []
    @State private var hoveredSliceTooltip: String?
    @State private var showStagedProjection = true

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroMetricsRow
                conflictBannerIfNeeded
                fleetScheduleCard
                displayCardsSection
            }
            .padding(22)
        }
    }

    // MARK: - Hero Metrics

    private var heroMetricsRow: some View {
        let onlineCount = appState.displays.filter(\.isOnline).count
        let staleCount = appState.displays.filter { appState.heartbeatStatus(for: $0).isWarning }.count
        let activeLineups = appState.allLineups.filter(\.enabled).count
        let pausedLineups = appState.allLineups.filter { !$0.enabled }.count
        let totalRefreshes = appState.displays.reduce(0) { $0 + $1.refreshesToday }
        let ruleCount = appState.allLineups.reduce(0) { $0 + $1.totalConditionCount }

        return HStack(spacing: 10) {
            metricCard(
                title: "Panels Online",
                value: "\(onlineCount)/\(appState.displays.count)",
                sub: staleCount > 0 ? "\(staleCount) stale" : nil,
                icon: "display.2",
                statusColor: staleCount > 0 ? StudioPalette.inkInterval : nil
            )
            metricCard(title: "Active Lineups", value: "\(activeLineups)", sub: "\(pausedLineups) paused", icon: "calendar.day.timeline.left")
            metricCard(title: "Refreshes Today", value: "\(totalRefreshes)", sub: "across fleet", icon: "arrow.2.squarepath")
            metricCard(title: "Condition Rules", value: "\(ruleCount)", sub: ruleCount == 0 ? "none yet" : "active gates", icon: "checklist")
            if appState.staging.pendingCount > 0 {
                metricCard(title: "Staged Changes", value: "\(appState.staging.pendingCount)", sub: "ready to deploy", icon: "paperplane", statusColor: StudioPalette.inkPending, highlight: true)
            }
        }
    }

    private func metricCard(title: String, value: String, sub: String? = nil, icon: String, statusColor: Color? = nil, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(statusColor ?? .secondary)
                Spacer()
                if let sub {
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundStyle(statusColor ?? .secondary)
                }
            }
            Text(value)
                .font(.system(size: 22, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .studioCard(cornerRadius: 10, tint: statusColor, isPending: highlight)
    }

    // MARK: - Conflict / Warning Banner

    @ViewBuilder
    private var conflictBannerIfNeeded: some View {
        let issues = appState.validationIssues
        if !issues.isEmpty {
            let errs = issues.filter { $0.severity == .error }.count
            let warns = issues.count - errs
            HStack(spacing: 12) {
                Image(systemName: errs > 0 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(errs > 0 ? StudioPalette.inkError : StudioPalette.inkInterval)
                VStack(alignment: .leading, spacing: 2) {
                    Text(errs > 0 ? "\(errs) schedule conflict(s) & \(warns) warning(s) detected" : "\(warns) schedule warning(s) to review")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(issues.first?.detail ?? "")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("Review") {
                    appState.showDeploySheet = true
                }
                .controlSize(.small)
            }
            .padding(12)
            .studioCard(cornerRadius: 12, tint: errs > 0 ? StudioPalette.inkError : StudioPalette.inkInterval)
        }
    }

    // MARK: - Hybrid A + C Fleet Schedule (Step Slices + Exact Next Change + Expandable Rows)

    private var fleetScheduleCard: some View {
        TimelineView(.everyMinute) { clock in
            fleetScheduleCardContent(nowDate: clock.date)
        }
    }

    private func fleetScheduleCardContent(nowDate: Date) -> some View {
        let tzId = appState.viewPayload?.now.tz
        let todayIndex = TimelineMath.currentWeekdayIndex(date: nowDate, timeZoneIdentifier: tzId)
        let weekday = ((todayIndex + appState.selectedDayOffset) % 7 + 7) % 7
        let isToday = appState.selectedDayOffset == 0
        let nowMin = isToday ? TimelineMath.currentMinuteOfDay(date: nowDate, timeZoneIdentifier: tzId) : nil

        let displayColW: CGFloat = 158
        let nextColW: CGFloat = 178
        let colGap: CGFloat = 14

        return VStack(alignment: .leading, spacing: 14) {
            // Single clean header row
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Fleet Schedule")
                            .font(.system(size: 15, weight: .semibold))
                        if appState.isRefreshing {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text("Refreshing…")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(StudioPalette.elevatedSurface))
                        }
                    }
                    if let hovered = hoveredSliceTooltip {
                        Text(hovered)
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                    } else if appState.isLoadingLineups {
                        Text("Loading lineups and cadence slices from Tesserae…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Click a row to expand steps, or click any bar to edit its lineup.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()

                Picker("Day", selection: Binding(
                    get: { appState.selectedDayOffset },
                    set: { offset in Task { await appState.selectDayOffset(offset) } }
                )) {
                    ForEach(0..<7, id: \.self) { offset in
                        let wd = (todayIndex + offset) % 7
                        let label = offset == 0 ? "Today" : (offset == 1 ? "Tmrw" : TimelineMath.weekdayAbbr[wd])
                        Text(label).tag(offset)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 360)
            }

            // Explicit Live vs After Deploy comparison bar — ONLY appears when local edits are waiting!
            if appState.staging.hasPendingChanges {
                let count = appState.staging.pendingCount
                HStack(spacing: 10) {
                    Image(systemName: showStagedProjection ? "eye.fill" : "antenna.radiowaves.left.and.right")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(showStagedProjection ? StudioPalette.inkPending : StudioPalette.inkCycle)

                    Text(
                        showStagedProjection
                            ? "Previewing \(count) unpublished change\(count == 1 ? "" : "s") — not live on Tesserae yet."
                            : "Showing what's currently live on Tesserae. \(count) local change\(count == 1 ? " is" : "s are") hidden."
                    )
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)

                    Spacer()

                    Picker("Schedule version", selection: $showStagedProjection) {
                        Text("Live on Tesserae").tag(false)
                        Text("After Deploy").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)

                    Button("Review & Deploy…") {
                        appState.showDeploySheet = true
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((showStagedProjection ? StudioPalette.inkPending : StudioPalette.inkCycle).opacity(0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder((showStagedProjection ? StudioPalette.inkPending : StudioPalette.inkCycle).opacity(0.32), lineWidth: 0.9)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Column headers + single floating "Now" pill on the 24h axis
            HStack(spacing: colGap) {
                Text("Display")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: displayColW, alignment: .leading)

                GeometryReader { geo in
                    ZStack(alignment: .bottomLeading) {
                        HStack {
                            ForEach([0, 4, 8, 12, 16, 20, 24], id: \.self) { hour in
                                Text(String(format: "%02d", hour))
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                if hour < 24 { Spacer(minLength: 0) }
                            }
                        }
                        if let nowMin {
                            let x = geo.size.width * CGFloat(nowMin) / 1440.0
                            Text(TimelineMath.formatHHMM(nowMin))
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(StudioPalette.inkError))
                                .position(x: min(max(22, x), max(22, geo.size.width - 22)), y: 8)
                        }
                    }
                }
                .frame(height: 30)

                Text("Next Change")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: nextColW, alignment: .leading)
            }
            .padding(.horizontal, 10)

            // Rows — red Now line spans each collapsed track row seamlessly and stops cleanly above opaque drawers
            VStack(spacing: 0) {
                ForEach(Array(appState.displays.enumerated()), id: \.element.id) { rowIdx, display in
                    scheduleRow(
                        display: display,
                        weekday: weekday,
                        isToday: isToday,
                        nowMin: nowMin,
                        displayColW: displayColW,
                        nextColW: nextColW,
                        colGap: colGap
                    )
                    if rowIdx < appState.displays.count - 1 {
                        Divider()
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(StudioPalette.cardSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(StudioPalette.hairline, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if hasAnyStackedLanes(weekday: weekday) {
                HStack(spacing: 16) {
                    legendSwatch(color: StudioPalette.inkCycle.opacity(0.75), label: "Active winner (higher priority)")
                    legendHatchedSwatch(label: "Yields to higher priority")
                    legendSwatch(color: StudioPalette.inkError.opacity(0.7), label: "Equal-priority clash")
                    legendHatchedQuietSwatch(label: "Quiet hours")
                    Spacer()
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            }
        }
        .padding(18)
        .studioCard(cornerRadius: 16)
    }

    private func hasAnyStackedLanes(weekday: Int) -> Bool {
        let includeStaged = appState.staging.hasPendingChanges && showStagedProjection
        return appState.displays.contains { d in
            let lineups = appState.staging.lineups(forDisplay: d.id, includeStaged: includeStaged)
            return TimelineMath.buildScheduleLanes(for: lineups, day: weekday).count > 1
        }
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

    private func legendHatchedQuietSwatch(label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(StudioPalette.inkPaused.opacity(0.24))
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                .frame(width: 10, height: 10)
            Text(label)
        }
    }

    @ViewBuilder
    private func scheduleRow(
        display: DisplayView,
        weekday: Int,
        isToday: Bool,
        nowMin: Int?,
        displayColW: CGFloat,
        nextColW: CGFloat,
        colGap: CGFloat
    ) -> some View {
        let isExpanded = expandedDisplayIds.contains(display.id)
        let includeStaged = appState.staging.hasPendingChanges && showStagedProjection
        let activeLineups = appState.staging.lineups(forDisplay: display.id, includeStaged: includeStaged)
        let enabledLineups = activeLineups.filter(\.enabled)
        let lanes = TimelineMath.buildScheduleLanes(for: activeLineups, day: weekday, nowMinute: nowMin, isToday: isToday)
        let isStacked = lanes.count > 1
        let anyConflict = lanes.contains(where: \.hasConflict)
        let primaryLineup = lanes.first?.lineup ?? enabledLineups.first
        let hasPending = appState.stagedChanges.contains { $0.deviceIds.contains(display.id) }
        let pauseSegments = TimelineMath.quietHoursSegments(for: display.pause, on: weekday)

        let slices: [ScheduleSlice] = lanes.flatMap(\.slices)

        let secondaryPriorityHint: String? = {
            guard isStacked, let top = lanes.first, top.lineup.whenMode == .between else { return nil }
            let startMin = TimelineMath.parseHHMM(top.lineup.startTime, allow24: false) ?? 0
            if let nowMin, startMin > nowMin {
                return "P\(top.lineup.priority) at \(top.lineup.startTime)"
            }
            return "P\(top.lineup.priority) \(top.lineup.startTime)–\(top.lineup.endTime.isEmpty ? "24:00" : top.lineup.endTime)"
        }()

        let currentStepName: String = {
            if let s = display.onScreen?.name, !s.isEmpty { return s }
            if let lineup = primaryLineup,
               let nowMin,
               let idx = TimelineMath.currentStepIndex(for: lineup, day: weekday, minute: nowMin),
               lineup.steps.indices.contains(idx) {
                return appState.dashboardMap[lineup.steps[idx].pageId]?.name ?? lineup.steps[idx].pageId
            }
            return display.sizeLabel
        }()

        let nextChangeInfo: (time: String, sub: String) = {
            if let next = display.nextUpdate, !next.atLabel.isEmpty {
                let targetName = next.name.isEmpty ? next.inLabel : next.name
                return (next.atLabel, targetName.isEmpty ? next.inLabel : "→ \(targetName)")
            }
            if appState.isLoadingLineups {
                return ("Loading…", "Fetching schedule")
            }
            if let lineup = primaryLineup, lineup.whenMode == .at {
                return (lineup.startTime, "Daily push")
            }
            if enabledLineups.isEmpty {
                return ("Paused", display.pause.map { "Sleep \($0.label)" } ?? "No active lineup")
            }
            return ("—", display.nextLine.text.isEmpty ? "Scheduled" : display.nextLine.text)
        }()

        VStack(spacing: 0) {
            HStack(alignment: isStacked ? .top : .center, spacing: colGap) {
                // Left column: Display + status + currently showing dashboard
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        if isExpanded {
                            expandedDisplayIds.remove(display.id)
                        } else {
                            expandedDisplayIds.insert(display.id)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(StudioPalette.colorForStatus(display.link.state))
                            .frame(width: 7.5, height: 7.5)
                            .help(display.link.label.isEmpty ? display.link.state.capitalized : display.link.label)

                        VStack(alignment: .leading, spacing: 1.5) {
                            HStack(spacing: 4) {
                                Text(display.name)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .lineLimit(1)
                                if hasPending {
                                    Circle().fill(StudioPalette.inkPending).frame(width: 5.5, height: 5.5)
                                }
                                if isStacked {
                                    Text("\(lanes.count) lanes")
                                        .inkBadge(color: anyConflict ? StudioPalette.inkError : StudioPalette.inkInterval)
                                }
                            }
                            Text(currentStepName)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: displayColW, alignment: .leading)
                    .padding(.top, isStacked ? 2 : 0)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Center column: Single compact bar OR stacked priority lanes when overlapping
                if isStacked {
                    VStack(spacing: 4) {
                        ForEach(Array(lanes.enumerated()), id: \.element.id) { laneIdx, lane in
                            cadenceTrack(
                                display: display,
                                slices: lane.slices,
                                pauseSegments: pauseSegments,
                                primaryLineup: lane.lineup,
                                laneIndex: laneIdx,
                                preemptions: lane.preemptions,
                                showPriorityBadge: true,
                                rowHasConflict: lane.hasConflict
                            )
                            .frame(height: 26)
                        }
                    }
                } else {
                    cadenceTrack(
                        display: display,
                        slices: slices,
                        pauseSegments: pauseSegments,
                        primaryLineup: primaryLineup,
                        laneIndex: 0,
                        preemptions: [],
                        showPriorityBadge: false,
                        rowHasConflict: false
                    )
                    .frame(height: 30)
                }

                // Right column: Proposal C exact next change + optional secondary priority hint + expand chevron
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        if isExpanded {
                            expandedDisplayIds.remove(display.id)
                        } else {
                            expandedDisplayIds.insert(display.id)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text(nextChangeInfo.time)
                                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(enabledLineups.isEmpty ? .secondary : .primary)
                                if let nextIn = display.nextUpdate?.inLabel, !nextIn.isEmpty, !enabledLineups.isEmpty {
                                    Text(nextIn)
                                        .font(.system(size: 10.5).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Text(nextChangeInfo.sub)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if let hint = secondaryPriorityHint {
                                Text(hint)
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(anyConflict ? StudioPalette.inkError : StudioPalette.inkInterval)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                    .frame(width: nextColW, alignment: .leading)
                    .padding(.top, isStacked ? 2 : 0)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isExpanded ? StudioPalette.cardSurface : StudioPalette.cardSurface)
            .overlay {
                if let nowMin {
                    HStack(spacing: colGap) {
                        Color.clear.frame(width: displayColW)
                        GeometryReader { geo in
                            let x = geo.size.width * CGFloat(nowMin) / 1440.0
                            Rectangle()
                                .fill(StudioPalette.inkError.opacity(0.85))
                                .frame(width: 1.5)
                                .offset(x: x - 0.75)
                        }
                        Color.clear.frame(width: nextColW)
                    }
                    .padding(.horizontal, 10)
                    .allowsHitTesting(false)
                }
            }
            .zIndex(1)

            // Solid, clipped native-feeling disclosure drawer (never translucent, no Now line slicing through text)
            if isExpanded {
                expandedRowDetail(display: display, lineups: activeLineups, weekday: weekday, nowMin: nowMin)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .zIndex(0)
            }
        }
        .clipped()
    }

    private func cadenceTrack(
        display: DisplayView,
        slices: [ScheduleSlice],
        pauseSegments: [PauseSegment],
        primaryLineup: EditableLineup?,
        laneIndex: Int,
        preemptions: [PreemptionWindow],
        showPriorityBadge: Bool,
        rowHasConflict: Bool
    ) -> some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let height = geo.size.height

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(StudioPalette.paperBackground.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(rowHasConflict ? StudioPalette.inkError.opacity(0.55) : StudioPalette.hairline, lineWidth: rowHasConflict ? 1.0 : 0.7)
                    )

                // Device quiet hours + alternating step-colored slices + preemption overlays rendered in ONE fast Canvas
                Canvas { ctx, size in
                    let w = size.width
                    let h = size.height

                    // Subtle 4-hour guide lines
                    for hour in [4, 8, 12, 16, 20] {
                        let gx = w * CGFloat(hour) / 24.0
                        let alpha: Double = hour == 12 ? 0.11 : 0.05
                        ctx.fill(Path(CGRect(x: gx, y: 2, width: 1, height: h - 4)), with: .color(Color.primary.opacity(alpha)))
                    }

                    // Step-colored cadence slices (offset hue gently per stacked lane for instant visual separation)
                    for slice in slices {
                        let sx = w * CGFloat(slice.startMin) / 1440.0
                        let sw = max(slice.kind == "daily" ? 6 : 2, w * CGFloat(slice.endMin - slice.startMin) / 1440.0)
                        let isPreempted = preemptions.contains { slice.startMin < $0.endMin && $0.startMin < slice.endMin && !$0.isConflict }
                        let color = StudioPalette.stepColor(index: slice.stepIndex + (laneIndex * 2), kind: slice.kind)
                        let baseOpacity: Double = slice.isCurrent ? 0.94 : (slice.stepIndex % 2 == 0 ? 0.56 : 0.36)
                        let opacity: Double = isPreempted ? baseOpacity * 0.28 : baseOpacity
                        let rect = CGRect(x: sx, y: 3, width: sw, height: h - 6)
                        ctx.fill(Path(rect), with: .color(color.opacity(opacity)))
                        ctx.fill(Path(CGRect(x: sx + sw - 0.8, y: 3, width: 0.8, height: h - 6)), with: .color(StudioPalette.paperBackground.opacity(0.32)))
                    }

                    // Hatched preemption / equal-priority conflict overlays
                    for prem in preemptions {
                        let sx = w * CGFloat(prem.startMin) / 1440.0
                        let sw = max(4, w * CGFloat(prem.endMin - prem.startMin) / 1440.0)
                        let rect = CGRect(x: sx, y: 2.5, width: sw, height: h - 5)
                        let tint = prem.isConflict ? StudioPalette.inkError : Color.primary
                        ctx.fill(Path(rect), with: .color((prem.isConflict ? StudioPalette.inkError : StudioPalette.paperBackground).opacity(prem.isConflict ? 0.14 : 0.26)))
                        ctx.drawLayer { layer in
                            layer.clip(to: Path(rect))
                            var x = sx - h
                            let endX = sx + sw + h
                            while x < endX {
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: h))
                                p.addLine(to: CGPoint(x: x + h, y: 0))
                                layer.stroke(p, with: .color(tint.opacity(prem.isConflict ? 0.25 : 0.12)), lineWidth: 1)
                                x += 7
                            }
                        }
                        ctx.stroke(Path(rect), with: .color(tint.opacity(prem.isConflict ? 0.65 : 0.28)), style: StrokeStyle(lineWidth: 0.9, dash: [3, 2.5]))
                    }

                    // Quiet-hours mask drawn ON TOP of slices so held windows visibly sleep (no active color blocks inside 02:00–06:00)
                    for pause in pauseSegments {
                        let sx = w * CGFloat(pause.startMin) / 1440.0
                        let sw = max(4, w * CGFloat(pause.endMin - pause.startMin) / 1440.0)
                        let rect = CGRect(x: sx, y: 2, width: sw, height: h - 4)
                        let shape = Path(roundedRect: rect, cornerRadius: 4)
                        ctx.fill(shape, with: .color(StudioPalette.elevatedSurface.opacity(0.92)))
                        ctx.fill(shape, with: .color(StudioPalette.inkPaused.opacity(0.10)))
                        ctx.drawLayer { layer in
                            layer.clip(to: shape)
                            var x = sx - h
                            let endX = sx + sw + h
                            while x < endX {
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
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let pt):
                        let minute = Int(max(0, min(1439, (pt.x / max(1, width)) * 1440.0)))
                        let quietHit = pauseSegments.first { Double(minute) >= $0.startMin && Double(minute) < $0.endMin }
                        if let hit = slices.first(where: { minute >= $0.startMin && minute < $0.endMin }) {
                            let dashName = appState.dashboardMap[hit.pageId]?.name ?? hit.pageId
                            let prem = preemptions.first { minute >= $0.startMin && minute < $0.endMin }
                            let suffix: String = {
                                if let quietHit {
                                    return " · Held (\(quietHit.label.isEmpty ? "quiet hours" : quietHit.label))"
                                }
                                if let prem {
                                    return prem.isConflict
                                        ? " · ⚠ Clash with \(prem.winnerName) (P\(prem.winnerPriority))"
                                        : " · Yields to \(prem.winnerName) (P\(prem.winnerPriority))"
                                }
                                return showPriorityBadge && primaryLineup != nil ? " · P\(primaryLineup!.priority)" : ""
                            }()
                            let tip = "\(display.name) · \(TimelineMath.formatHHMM(hit.startMin))–\(TimelineMath.formatHHMM(hit.endMin, asEnd: true)) · \(dashName)\(hit.dwellMinutes > 0 ? " (\(hit.dwellMinutes)m)" : "")\(suffix)"
                            if hoveredSliceTooltip != tip { hoveredSliceTooltip = tip }
                        } else if let quietHit {
                            let tip = "\(display.name) · \(TimelineMath.formatHHMM(Int(quietHit.startMin)))–\(TimelineMath.formatHHMM(Int(quietHit.endMin), asEnd: true)) · Quiet hours (pushes held)"
                            if hoveredSliceTooltip != tip { hoveredSliceTooltip = tip }
                        } else if hoveredSliceTooltip != nil {
                            hoveredSliceTooltip = nil
                        }
                    case .ended:
                        if hoveredSliceTooltip != nil { hoveredSliceTooltip = nil }
                    }
                }
                .onTapGesture { pt in
                    let minute = Int(max(0, min(1439, (pt.x / max(1, width)) * 1440.0)))
                    if let hit = slices.first(where: { minute >= $0.startMin && minute < $0.endMin }),
                       let target = appState.staging.working[hit.lineupId] ?? appState.staging.baseline[hit.lineupId] {
                        appState.editingLineup = target
                    } else if let primaryLineup {
                        appState.editingLineup = primaryLineup
                    }
                }

                // Inline "Yields to P10" / "Clash" labels on wide preemption overlays
                ForEach(preemptions) { prem in
                    let sx = width * CGFloat(prem.startMin) / 1440.0
                    let sw = max(4, width * CGFloat(prem.endMin - prem.startMin) / 1440.0)
                    if sw > 78 {
                        Text(prem.isConflict ? "Clash P\(prem.winnerPriority)" : "Yields to P\(prem.winnerPriority)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(prem.isConflict ? StudioPalette.inkError : .secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(StudioPalette.cardSurface.opacity(0.84)))
                            .frame(width: sw, height: height - 4)
                            .offset(x: sx)
                            .allowsHitTesting(false)
                    }
                }

                // Quiet "Sleep" label over every wide quiet-hours mask (active OR paused)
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

                // Calm floating summary pill — shifts right past any morning quiet window so "Sleep" stays readable!
                if appState.isLoadingLineups && slices.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Loading schedule…")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .allowsHitTesting(false)
                } else if let primaryLineup {
                    let badgeText = lineupPillLabel(for: primaryLineup)
                    let pillLeadingOffset: CGFloat = {
                        if let earlySleep = pauseSegments.first(where: { $0.startMin < 360 && $0.endMin > 60 }) {
                            let sleepEndX = width * CGFloat(earlySleep.endMin) / 1440.0
                            return min(max(6, sleepEndX + 8), max(6, width - 180))
                        }
                        return 6
                    }()
                    HStack(spacing: 4) {
                        if showPriorityBadge {
                            Text("P\(primaryLineup.priority)")
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 4)
                                .padding(.vertical, 0.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(rowHasConflict ? StudioPalette.inkError : StudioPalette.stepColor(index: laneIndex * 2, kind: primaryLineup.resolvedKind))
                                )
                                .foregroundStyle(.white)
                        }
                        Text(badgeText)
                            .font(.system(size: showPriorityBadge ? 10 : 10.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, showPriorityBadge ? 5 : 7)
                    .padding(.vertical, showPriorityBadge ? 1.5 : 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(StudioPalette.cardSurface.opacity(0.92))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(StudioPalette.hairline, lineWidth: 0.6)
                    )
                    .padding(.leading, pillLeadingOffset)
                    .allowsHitTesting(false)
                } else {
                    HStack {
                        Spacer()
                        Text("Paused — expand or add lineup")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .padding(.trailing, 8)
                    }
                    .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    /// Formats a clean pill showing actual step dwells (e.g. "Rotation · 4×15m") without repeating cadence words.
    private func lineupPillLabel(for lineup: EditableLineup) -> String {
        if lineup.whenMode == .at {
            return "\(lineup.name) · Daily \(lineup.startTime)"
        }
        let dwells = lineup.steps.map { $0.effectiveDwell(defaultInterval: lineup.intervalMinutes) }
        if lineup.steps.count > 1 {
            let unique = Set(dwells)
            if unique.count == 1, let single = unique.first {
                return "\(lineup.name) · \(lineup.steps.count)×\(single)m"
            }
            return "\(lineup.name) · \(lineup.steps.count) steps"
        }
        let lowerName = lineup.name.lowercased()
        let interval = dwells.first ?? lineup.intervalMinutes
        if lowerName.contains("every \(interval) min") || lowerName.contains("\(interval)m") {
            return lineup.name
        }
        return "\(lineup.name) · \(interval)m"
    }

    private func expandedRowDetail(
        display: DisplayView,
        lineups: [EditableLineup],
        weekday: Int,
        nowMin: Int?
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(lineups.isEmpty
                         ? "No lineups assigned to \(display.name)."
                         : "\(lineups.count) \(lineups.count == 1 ? "lineup" : "lineups") assigned to \(display.name)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    if let pause = display.pause {
                        Text("·").foregroundStyle(.tertiary)
                        Label("Quiet hours \(pause.label)", systemImage: "moon.zzz")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Button("Open Panel") {
                        appState.selection = .display(display.id)
                    }
                    .controlSize(.mini)

                    if lineups.isEmpty {
                        Button("New Lineup") {
                            appState.newLineupDefaultDisplayId = display.id
                            appState.showNewLineupSheet = true
                        }
                        .controlSize(.mini)
                    }

                    Spacer(minLength: 0)
                }

                ForEach(lineups) { lineup in
                    let activeIdx = nowMin.flatMap { TimelineMath.currentStepIndex(for: lineup, day: weekday, minute: $0) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(lineup.name)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(lineup.enabled ? .primary : .secondary)
                                .lineLimit(1)

                            Text(lineup.enabled ? lineup.kindDisplayName : "Paused")
                                .neutralTag()
                            if lineup.smartSync {
                                Text("Smart Sync").neutralTag()
                            }
                            if let change = appState.staging.changeKind(for: lineup.id) {
                                StagedBadgeView(kind: change)
                            }
                            Text("\(TimelineMath.estimatedRefreshesPerDay(for: lineup))/day")
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(.secondary)

                            Divider()
                                .frame(height: 14)

                            if !lineup.isNew {
                                Button("Push Now") {
                                    Task { await appState.pushLineupNow(id: lineup.id) }
                                }
                                .controlSize(.mini)
                            }
                            Button("Edit") {
                                appState.editingLineup = lineup
                            }
                            .controlSize(.mini)

                            Spacer(minLength: 0)
                        }

                        FlowLayout(spacing: 6) {
                            ForEach(Array(lineup.steps.enumerated()), id: \.element.id) { idx, step in
                                let dashName = appState.dashboardMap[step.pageId]?.name ?? step.pageId
                                let isCurrent = activeIdx == idx && lineup.enabled
                                let color = StudioPalette.stepColor(index: idx, kind: lineup.resolvedKind)
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(color)
                                        .frame(width: 6.5, height: 6.5)
                                    Text("\(idx + 1). \(dashName)")
                                        .font(.system(size: 11, weight: isCurrent ? .semibold : .regular))
                                    Text("\(step.effectiveDwell(defaultInterval: lineup.intervalMinutes))m")
                                        .font(.system(size: 10.5).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    if !step.conditions.isEmpty {
                                        Image(systemName: "checklist")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isCurrent ? color.opacity(0.12) : StudioPalette.elevatedSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(isCurrent ? color.opacity(0.55) : StudioPalette.hairline, lineWidth: isCurrent ? 1.0 : 0.6)
                                )
                            }
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(StudioPalette.cardSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(StudioPalette.hairline, lineWidth: 0.7)
                    )
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.bottom, 12)
        }
        .background(StudioPalette.elevatedSurface)
    }

    // MARK: - Display Cards Grid

    private var displayCardsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Panels")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("Select a panel for telemetry, previews, and lineups")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 310, maximum: 440), spacing: 14)], spacing: 14) {
                ForEach(appState.displays) { display in
                    displayCard(display)
                }
            }
        }
    }

    private func displayCard(_ display: DisplayView) -> some View {
        let bat = appState.batteryByDevice[display.id]
        let pendingForDevice = appState.stagedChanges.filter { $0.deviceIds.contains(display.id) }.count
        let hw = appState.hardwareInfoByDevice[display.id]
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
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(StudioPalette.bezelColor)
                        .padding(-4)
                    AuthenticatedImage(
                        path: display.previewThumbURL ?? display.onScreen?.dashboardId.flatMap { appState.dashboardMap[$0]?.thumbUrl },
                        aspectRatio: CGFloat(display.aspectRatio),
                        placeholderTitle: display.name
                    )
                }
                .frame(width: display.isPortrait ? 66 : 98)
                .padding(4)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(display.name)
                            .font(.system(size: 14, weight: .semibold))
                        if pendingForDevice > 0 {
                            Text("\(pendingForDevice) staged").inkBadge(color: StudioPalette.inkPending)
                        }
                        Spacer()
                        if hb.isWarning {
                            Label(hb.summary, systemImage: hb.health == .offline ? "wifi.slash" : "exclamationmark.triangle")
                                .inkBadge(color: hbColor)
                                .help(hb.detail)
                        } else {
                            Text(display.link.label.isEmpty ? display.link.state.capitalized : display.link.label)
                                .neutralTag()
                        }
                    }

                    Text(display.onScreen?.name ?? (display.nothingSent ? "Nothing sent yet" : (display.showTitle.isEmpty ? "Idle" : display.showTitle)))
                        .font(.system(size: 12))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if sync.isActionable {
                        Label(sync.shortBadgeLabel, systemImage: sync.kind == .queued ? "clock.arrow.circlepath" : (sync.kind == .held ? "pause.circle" : "hand.tap"))
                            .inkBadge(color: syncColor)
                            .help(sync.headline)
                    } else if let next = display.nextUpdate, !next.label.isEmpty {
                        Label(next.label, systemImage: "clock")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else if !display.nextLine.text.isEmpty {
                        Text(display.nextLine.text)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    HStack(spacing: 8) {
                        GamutSwatchView(gamut: display.gamut, greyLevels: display.greyLevels)
                        Spacer()
                        if let fw = appState.firmwareStatus(for: display), fw.updateAvailable {
                            Label("FW \(fw.displayAvailable)", systemImage: "arrow.down.circle")
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(StudioPalette.inkInterval)
                                .help("Firmware update available (\(fw.displayInstalled.isEmpty ? "unknown" : fw.displayInstalled) → \(fw.displayAvailable))")
                        }
                        if let pct = bat?.latestPercent {
                            Label("\(Int(pct.rounded()))%", systemImage: pct < 20 ? "battery.25" : (pct < 60 ? "battery.50" : "battery.100"))
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(pct < 20 ? StudioPalette.inkError : .secondary)
                        }
                        if hw?.touch == true {
                            Image(systemName: "hand.tap")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .help("Touch panel")
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 114, alignment: .topLeading)
            .studioCard(cornerRadius: 10, tint: hb.isWarning ? hbColor : nil, isHighlighted: hb.isWarning, isPending: pendingForDevice > 0)
        }
        .buttonStyle(.plain)
    }
}
