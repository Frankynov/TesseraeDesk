import SwiftUI
import UniformTypeIdentifiers
import TesseraeCore

public struct LineupEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var draft: EditableLineup
    @State private var showDashboardPicker = false
    @State private var expandedStepConditionId: UUID?
    @State private var draggedStepId: UUID?
    @State private var conditionTestResult: (stepId: UUID, text: String, passed: Bool)?
    @State private var testingStepId: UUID?
    @State private var showAdvanced = false

    public init(initial: EditableLineup) {
        _draft = State(initialValue: initial)
    }

    private var compatibleDashboards: [DashboardSummary] {
        appState.dashboards.filter { !$0.missing }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: StudioPalette.iconForKind(draft.resolvedKind))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    TextField("Lineup Name", text: $draft.name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16, weight: .semibold))
                    Text("\(draft.kindDisplayName) · Changes stage locally until you press Deploy")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle(draft.enabled ? "Enabled" : "Paused", isOn: $draft.enabled)
                    .toggleStyle(.switch)
            }
            .padding(18)
            .background(StudioPalette.cardSurface)

            Divider()

            // Scrollable form body
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    displaysCard
                    scheduleCard
                    stepsCard
                    fallbackDashboardCard
                    advancedCard
                    if !draft.isNew {
                        liveHardwareCard
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer actions
            HStack {
                Button("Delete (Stage)", role: .destructive) {
                    appState.stageDelete(id: draft.id)
                    dismiss()
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button {
                    appState.stageUpdate(draft, toastMessage: "Staged edits for \"\(draft.name)\" — hit Deploy")
                    dismiss()
                } label: {
                    Label("Stage Changes", systemImage: "tray.and.arrow.down")
                        .fontWeight(.medium)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            .background(StudioPalette.cardSurface)
        }
        .background(StudioPalette.paperBackground)
        .sheet(isPresented: $showDashboardPicker) {
            DashboardPickerSheet(
                dashboards: compatibleDashboards,
                preferredDeviceIds: Set(draft.deviceIds)
            ) { selected in
                draft.steps.append(EditableStep(pageId: selected.id))
            }
            .environment(appState)
            .frame(width: 580, height: 520)
        }
    }

    // MARK: - Displays

    private var displaysCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Target Displays")
                .font(.system(size: 13.5, weight: .semibold))

            FlowLayout(spacing: 8) {
                ForEach(appState.displays) { display in
                    let isSelected = draft.deviceIds.contains(display.id)
                    Button {
                        if isSelected {
                            draft.deviceIds.removeAll { $0 == display.id }
                        } else {
                            draft.deviceIds.append(display.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? StudioPalette.inkCycle : .secondary)
                            Text(display.name)
                                .font(.system(size: 12, weight: .medium))
                            Text(display.sizeLabel)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isSelected ? StudioPalette.inkCycle.opacity(0.14) : StudioPalette.elevatedSurface)
                        )
                        .overlay(
                            Capsule().strokeBorder(isSelected ? StudioPalette.inkCycle.opacity(0.55) : StudioPalette.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 14)
    }

    // MARK: - Schedule

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Schedule & Timing")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                if draft.whenMode != .manual {
                    Text("~\(TimelineMath.estimatedRefreshesPerDay(for: draft)) pushes/day")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Picker("When", selection: $draft.whenMode) {
                ForEach(WhenMode.allCases) { m in
                    Text(m.displayName).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: draft.whenMode) { _, mode in
                if mode == .manual {
                    draft.advance = "manual"
                } else {
                    if draft.startTime.isEmpty { draft.startTime = mode == .at ? "07:00" : "00:00" }
                    if mode == .between && draft.endTime.isEmpty { draft.endTime = "24:00" }
                    if draft.advance == "manual" { draft.advance = "timer" }
                }
            }

            if draft.whenMode != .manual {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.whenMode == .at ? "Push Time (HH:MM)" : "Start (HH:MM)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("07:00", text: $draft.startTime)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 13, design: .monospaced))
                            .frame(width: 96)
                    }

                    if draft.whenMode == .between {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("End (HH:MM / 24:00)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            TextField("24:00", text: $draft.endTime)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 13, design: .monospaced))
                                .frame(width: 96)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Default Dwell / Interval")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                Stepper(value: $draft.intervalMinutes, in: 1...10_080, step: draft.intervalMinutes >= 60 ? 15 : 5) {
                                    Text("\(draft.intervalMinutes) min")
                                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                        .frame(width: 68, alignment: .leading)
                                }
                            }
                        }
                    }
                    Spacer()
                }

                // Weekday toggles + quick presets
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Active Days")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Every day") { draft.daysOfWeek = Array(0...6) }.controlSize(.mini)
                        Button("Weekdays") { draft.daysOfWeek = Array(0...4) }.controlSize(.mini)
                        Button("Weekends") { draft.daysOfWeek = [5, 6] }.controlSize(.mini)
                    }
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { day in
                            let on = draft.daysOfWeek.contains(day)
                            Button {
                                if on {
                                    draft.daysOfWeek.removeAll { $0 == day }
                                } else {
                                    draft.daysOfWeek.append(day)
                                    draft.daysOfWeek.sort()
                                }
                            } label: {
                                Text(TimelineMath.weekdayAbbr[day])
                                    .font(.system(size: 11.5, weight: on ? .semibold : .regular))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? StudioPalette.inkCycle : StudioPalette.elevatedSurface))
                                    .foregroundStyle(on ? .white : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if draft.whenMode == .between, let summary = TimelineMath.activeWindowSummary(start: draft.startTime, end: draft.endTime) {
                    Text(summary)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(summary.contains("must differ") ? StudioPalette.inkError : .secondary)
                }

                // Live mini timeline preview (including target display quiet hours)
                let previewDay = draft.daysOfWeek.first ?? appState.selectedWeekdayIndex
                let firstPause = draft.deviceIds.compactMap { appState.displayMap[$0]?.pause }.first
                TimelineBarView(
                    segments: TimelineMath.projectedSegments(
                        for: draft,
                        day: previewDay,
                        colorIndex: 0
                    ),
                    pauses: TimelineMath.quietHoursSegments(for: firstPause, on: previewDay),
                    showHourLabels: true,
                    rowHeight: 24
                )
                .padding(.top, 2)

                let quietWarnings = draft.deviceIds.compactMap { deviceId -> (String, String, String)? in
                    guard let pause = appState.displayMap[deviceId]?.pause,
                          let overlap = TimelineMath.quietHoursOverlapSummary(
                            start: draft.startTime,
                            end: draft.endTime,
                            mode: draft.whenMode,
                            days: draft.daysOfWeek,
                            pause: pause
                          ) else { return nil }
                    return (appState.displayNamesMap[deviceId] ?? deviceId, pause.label, overlap)
                }
                ForEach(quietWarnings, id: \.0) { displayName, pauseLabel, overlap in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "moon.zzz.fill")
                            .foregroundStyle(StudioPalette.inkInterval)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Overlaps \(displayName)'s quiet hours (\(pauseLabel))")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text("Active during \(overlap). Tesserae will hold pushes during quiet hours.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(StudioPalette.inkInterval.opacity(0.11))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(StudioPalette.inkInterval.opacity(0.38), lineWidth: 0.9)
                    )
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 14)
    }

    // MARK: - Steps & Per-Step Conditions

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Dashboards in Sequence (\(draft.steps.count))")
                    .font(.system(size: 13.5, weight: .semibold))
                if draft.whenMode == .between && draft.steps.count > 1 {
                    Text("Cycle: \(TimelineMath.formatDuration(draft.totalCycleMinutes))")
                        .neutralTag()
                }
                Spacer()
                Button {
                    showDashboardPicker = true
                } label: {
                    Label("Add Dashboard", systemImage: "plus")
                }
                .controlSize(.small)
            }

            if draft.steps.isEmpty {
                Text("Add at least one dashboard to complete this lineup.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(draft.steps.enumerated()), id: \.element.id) { idx, step in
                        stepEditorRow(index: idx, step: step)
                            .opacity(draggedStepId == step.id ? 0.45 : 1.0)
                            .onDrag {
                                draggedStepId = step.id
                                return NSItemProvider(object: step.id.uuidString as NSString)
                            }
                            .onDrop(of: [.text], delegate: StepDropDelegate(
                                targetStepId: step.id,
                                steps: $draft.steps,
                                draggedStepId: $draggedStepId
                            ))
                    }
                }
                if draft.steps.count > 1 {
                    Text("Drag any card by its ⋮⋮ handle to reorder the sequence.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 14)
    }

    private func stepEditorRow(index idx: Int, step: EditableStep) -> some View {
        let dash = appState.dashboardMap[step.pageId]
        let isExpanded = expandedStepConditionId == step.id

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
                    .help("Drag to reorder step")

                Text("\(idx + 1)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)

                AuthenticatedImage(
                    path: dash?.thumbUrl,
                    aspectRatio: CGFloat(dash?.aspectRatio ?? 1.6)
                )
                .frame(width: 58, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(dash?.name ?? step.pageId)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let dash {
                            Text("\(dash.width)×\(dash.height)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if !step.conditions.isEmpty {
                            Text("\(step.conditions.count) rule(s)")
                                .neutralTag()
                        }
                        if draft.homePageId == step.pageId {
                            Text("Home").neutralTag()
                        }
                    }
                }

                Spacer()

                if draft.whenMode == .between {
                    HStack(spacing: 4) {
                        Text("Dwell")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        TextField(
                            "\(draft.intervalMinutes)",
                            text: Binding(
                                get: { draft.steps[idx].dwellMinutes.map { "\($0)" } ?? "" },
                                set: { draft.steps[idx].dwellMinutes = Int($0.trimmingCharacters(in: .whitespaces)) }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 48)
                        Text("m")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }

                // Move Up / Down
                HStack(spacing: 2) {
                    Button {
                        guard idx > 0 else { return }
                        draft.steps.swapAt(idx, idx - 1)
                    } label: {
                        Image(systemName: "chevron.up").font(.system(size: 10.5))
                    }
                    .buttonStyle(.borderless)
                    .disabled(idx == 0)

                    Button {
                        guard idx < draft.steps.count - 1 else { return }
                        draft.steps.swapAt(idx, idx + 1)
                    } label: {
                        Image(systemName: "chevron.down").font(.system(size: 10.5))
                    }
                    .buttonStyle(.borderless)
                    .disabled(idx == draft.steps.count - 1)
                }

                Button {
                    withAnimation(StudioMotion.snappy) {
                        expandedStepConditionId = isExpanded ? nil : step.id
                    }
                } label: {
                    Label("Rules", systemImage: step.conditions.isEmpty ? "plus.circle" : "checklist")
                        .font(.system(size: 11, weight: .medium))
                }
                .controlSize(.small)

                if !draft.isNew {
                    Button {
                        Task { await appState.pushStepNow(deckId: draft.id, pageId: step.pageId, displayId: draft.deviceIds.first) }
                    } label: {
                        Image(systemName: "arrow.up.forward.square")
                    }
                    .buttonStyle(.borderless)
                    .help("Push just this dashboard now")
                }

                Button {
                    draft.steps.remove(at: idx)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(StudioPalette.inkError)
                }
                .buttonStyle(.borderless)
            }

            if isExpanded {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Step Conditions (all must pass)")
                            .font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                        Button("+ Time") { draft.steps[idx].conditions.append(.timeWindow()) }.controlSize(.mini)
                        Button("+ Sun") { draft.steps[idx].conditions.append(.sun(.isDay)) }.controlSize(.mini)
                        Button("+ HA Entity") { draft.steps[idx].conditions.append(.haEntity()) }.controlSize(.mini)
                        if !draft.steps[idx].conditions.isEmpty {
                            Button {
                                Task {
                                    testingStepId = step.id
                                    let res = await appState.testConditionsLive(draft.steps[idx].conditions)
                                    testingStepId = nil
                                    switch res {
                                    case .success(let r):
                                        let obs = r.results.map { "\($0.passed ? "PASS" : "FAIL"): \($0.observed)" }.joined(separator: " · ")
                                        conditionTestResult = (step.id, obs.isEmpty ? (r.allPassed ? "All passed" : "Failed") : obs, r.allPassed)
                                    case .failure(let e):
                                        conditionTestResult = (step.id, e.localizedDescription, false)
                                    }
                                }
                            } label: {
                                if testingStepId == step.id {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Label("Test Live", systemImage: "bolt.fill")
                                }
                            }
                            .controlSize(.mini)
                        }
                    }

                    ForEach(Array(draft.steps[idx].conditions.enumerated()), id: \.element.id) { cIdx, _ in
                        ConditionEditorRow(
                            condition: $draft.steps[idx].conditions[cIdx],
                            haEntities: appState.haEntities
                        ) {
                            draft.steps[idx].conditions.remove(at: cIdx)
                        }
                    }

                    if let res = conditionTestResult, res.stepId == step.id {
                        HStack(spacing: 6) {
                            Image(systemName: res.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                .foregroundStyle(res.passed ? StudioPalette.inkLive : StudioPalette.inkError)
                            Text(res.text)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(res.passed ? StudioPalette.inkLive : StudioPalette.inkError)
                        }
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 6).fill((res.passed ? StudioPalette.inkLive : StudioPalette.inkError).opacity(0.08)))
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(StudioPalette.elevatedSurface))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
    }

    // MARK: - Fallback Dashboard (MCP-backed)

    private var fallbackDashboardCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Fallback Dashboard")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text("MCP")
                            .neutralTag()
                    }
                    Text("Shown automatically when no step's conditions pass instead of freezing on the previous frame.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Fallback Dashboard", selection: $draft.fallbackPageId) {
                    Text("None (hold previous frame)").tag("")
                    ForEach(compatibleDashboards) { dash in
                        Text("\(dash.name) (\(dash.width)×\(dash.height))").tag(dash.id)
                    }
                }
                .labelsHidden()
                .frame(minWidth: 230, maxWidth: 280)
            }

            if !appState.hasMCPTokenConfigured && !draft.fallbackPageId.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "key.horizontal.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioPalette.inkInterval)
                    Text("Add an optional MCP Bearer token in Settings → Integrations to deploy fallback page changes.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 14)
    }

    // MARK: - Advanced Options

    private var advancedCard: some View {
        DisclosureGroup("Advanced Rules, Smart Sync & Priority", isExpanded: $showAdvanced) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Step Selection Mode")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Picker("", selection: $draft.advanceMode) {
                            ForEach(AdvanceMode.allCases) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Priority (-1000..1000)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("0", value: $draft.priority, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5, design: .monospaced))
                            .frame(width: 85)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Min Hold (min)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("5", value: $draft.minHoldMinutes, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5, design: .monospaced))
                            .frame(width: 75)
                    }
                    Spacer()
                }

                HStack(spacing: 20) {
                    Toggle("Smart Sync (render right before wake)", isOn: $draft.smartSync)
                    if draft.smartSync {
                        HStack(spacing: 4) {
                            Text("Lead:")
                            TextField("10", value: $draft.smartSyncLeadS, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, design: .monospaced))
                                .frame(width: 55)
                            Text("s")
                        }
                    }
                    if draft.whenMode != .manual {
                        Toggle("Taps flip pages too", isOn: Binding(
                            get: { draft.tapsFlip },
                            set: { draft.tapsFlip = $0 }
                        ))
                    }
                    Spacer()
                }

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ready Cache Cadence")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Picker("", selection: $draft.readyCadence) {
                            Text("When requested").tag("request")
                            Text("Warm once (0m)").tag("0")
                            Text("Every 5m").tag("5")
                            Text("Every 15m").tag("15")
                            Text("Every 30m").tag("30")
                            Text("Every 60m").tag("60")
                        }
                        .labelsHidden()
                        .frame(width: 155)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Home Return Timeout (m)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("0", value: $draft.homeTimeoutMinutes, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5, design: .monospaced))
                            .frame(width: 80)
                    }

                    if !draft.steps.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Home Dashboard")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            Picker("", selection: $draft.homePageId) {
                                Text("First step").tag("")
                                ForEach(draft.steps) { s in
                                    Text(appState.dashboardMap[s.pageId]?.name ?? s.pageId).tag(s.pageId)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 210)
                        }
                    }
                    Spacer()
                }
            }
            .padding(.top, 10)
        }
        .font(.system(size: 13.5, weight: .semibold))
        .padding(16)
        .studioCard(cornerRadius: 10)
    }

    // MARK: - Live Hardware Footer Card

    private var liveHardwareCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Live Hardware Actions")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("These act immediately on the physical display(s) using the currently deployed lineup.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await appState.stepLineup(id: draft.id, direction: "prev") }
            } label: {
                Label("Prev", systemImage: "backward.frame")
            }
            Button {
                Task { await appState.stepLineup(id: draft.id, direction: "next") }
            } label: {
                Label("Next", systemImage: "forward.frame")
            }
            Button {
                Task { await appState.pushLineupNow(id: draft.id) }
            } label: {
                Label("Push Now", systemImage: "arrow.up.forward.square")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .studioCard(cornerRadius: 10)
    }
}

// MARK: - Reusable Condition Row Editor

public struct ConditionEditorRow: View {
    @Binding public var condition: LineupCondition
    public let haEntities: [HAEntityOption]
    public let onDelete: () -> Void

    @State private var showEntityPicker = false

    public init(condition: Binding<LineupCondition>, haEntities: [HAEntityOption], onDelete: @escaping () -> Void) {
        self._condition = condition
        self.haEntities = haEntities
        self.onDelete = onDelete
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Picker("", selection: $condition.sourceKind) {
                    ForEach(ConditionKind.allCases) { k in
                        Text(k.displayName).tag(k)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .onChange(of: condition.sourceKind) { _, newKind in
                    switch newKind {
                    case .timeWindow: condition.operatorName = "in"
                    case .sun: condition.operatorName = SunOperator.isDay.rawValue
                    case .haEntity: condition.operatorName = HAOperator.equals.rawValue
                    }
                }

                switch condition.sourceKind {
                case .timeWindow:
                    TextField("08:00", text: $condition.startLocal)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 64)
                    Text("to").font(.system(size: 11)).foregroundStyle(.secondary)
                    TextField("22:00", text: $condition.endLocal)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 64)
                    Text(condition.daysOfWeek.isEmpty ? "Every day" : TimelineMath.formatDays(condition.daysOfWeek))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)

                case .sun:
                    Picker("", selection: $condition.operatorName) {
                        ForEach(SunOperator.allCases) { op in
                            Text(op.displayName).tag(op.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    HStack(spacing: 4) {
                        Text("offset")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        TextField("0", value: $condition.offsetMinutes, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(width: 52)
                        Text("m").font(.system(size: 10.5)).foregroundStyle(.secondary)
                    }

                case .haEntity:
                    Button {
                        showEntityPicker = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text(condition.sourceId.isEmpty ? "Pick entity…" : condition.sourceId)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .frame(minWidth: 170, maxWidth: 230, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(StudioPalette.elevatedSurface))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showEntityPicker, arrowEdge: .bottom) {
                        HAEntityPickerPopover(
                            entities: haEntities,
                            selectedId: $condition.sourceId,
                            onClose: { showEntityPicker = false }
                        )
                    }

                    Picker("", selection: $condition.operatorName) {
                        ForEach(HAOperator.allCases) { op in
                            Text(op.displayName).tag(op.rawValue)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 130)

                    if HAOperator(rawValue: condition.operatorName)?.isNumeric == true {
                        TextField("0", value: $condition.numberValue, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(width: 68)
                    } else {
                        TextField(condition.operatorName == "in" ? "a, b" : "value", text: $condition.textValue)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(width: 82)
                    }

                    Picker("", selection: $condition.ifUnknown) {
                        Text("If down: Pass").tag("pass")
                        Text("If down: Fail").tag("fail")
                    }
                    .labelsHidden()
                    .frame(width: 105)
                }

                Spacer()

                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }

            if condition.sourceKind == .timeWindow {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { day in
                        let effectiveDays = condition.daysOfWeek.isEmpty ? Array(0...6) : condition.daysOfWeek
                        let isOn = effectiveDays.contains(day)
                        Button {
                            var next = Set(effectiveDays)
                            if isOn {
                                if next.count > 1 { next.remove(day) }
                            } else {
                                next.insert(day)
                            }
                            condition.daysOfWeek = Array(next).sorted()
                        } label: {
                            Text(TimelineMath.weekdayAbbr[day])
                                .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isOn ? Color.accentColor : StudioPalette.elevatedSurface)
                                )
                                .foregroundStyle(isOn ? .white : .secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Button("All") { condition.daysOfWeek = Array(0...6) }.controlSize(.mini)
                    Button("Weekdays") { condition.daysOfWeek = Array(0...4) }.controlSize(.mini)
                    Button("Weekends") { condition.daysOfWeek = [5, 6] }.controlSize(.mini)
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.cardSurface))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(StudioPalette.hairline, lineWidth: 0.6))
    }
}

// MARK: - Searchable HA Entity Picker Popover

private struct HAEntityPickerPopover: View {
    let entities: [HAEntityOption]
    @Binding var selectedId: String
    let onClose: () -> Void

    @State private var query = ""
    @State private var selectedDomain = "all"

    private var domains: [String] {
        let unique = Set(entities.map(\.domain).filter { !$0.isEmpty })
        return ["all"] + unique.sorted()
    }

    private var filtered: [HAEntityOption] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entities.filter { ent in
            if selectedDomain != "all" && ent.domain != selectedDomain { return false }
            if q.isEmpty { return true }
            return ent.value.lowercased().contains(q)
                || ent.label.lowercased().contains(q)
                || ent.state.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(
                    entities.isEmpty ? "Enter entity_id (e.g. sun.sun)" : "Search \(entities.count) entities…",
                    text: $query
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .onSubmit {
                    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let first = filtered.first {
                        selectedId = first.value
                        onClose()
                    } else if !trimmed.isEmpty {
                        selectedId = trimmed
                        onClose()
                    }
                }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(StudioPalette.elevatedSurface))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))

            if domains.count > 2 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(domains.prefix(12), id: \.self) { dom in
                            Button {
                                selectedDomain = dom
                            } label: {
                                Text(dom == "all" ? "All" : dom.replacingOccurrences(of: "_", with: " "))
                                    .font(.system(size: 10.5, weight: selectedDomain == dom ? .semibold : .regular))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(selectedDomain == dom ? Color.accentColor : StudioPalette.elevatedSurface))
                                    .foregroundStyle(selectedDomain == dom ? .white : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Divider()

            let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if filtered.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(entities.isEmpty ? "No HA entities loaded from Tesserae." : "No entities match \"\(cleanQuery)\".")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    if !cleanQuery.isEmpty {
                        Button("Use custom \"\(cleanQuery)\"") {
                            selectedId = cleanQuery
                            onClose()
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(filtered.prefix(150)) { ent in
                            let isSelected = selectedId == ent.value
                            Button {
                                selectedId = ent.value
                                onClose()
                            } label: {
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(ent.label)
                                            .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                                            .lineLimit(1)
                                        Text(ent.value)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if !ent.state.isEmpty {
                                        Text(ent.state)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(RoundedRectangle(cornerRadius: 4).fill(StudioPalette.elevatedSurface))
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? StudioPalette.inkCycle.opacity(0.14) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 220)
            }
        }
        .padding(10)
        .frame(width: 360)
    }
}

// MARK: - Drag-and-Drop Step Reordering

private struct StepDropDelegate: DropDelegate {
    let targetStepId: UUID
    @Binding var steps: [EditableStep]
    @Binding var draggedStepId: UUID?

    func dropEntered(info: DropInfo) {
        guard let draggedStepId,
              draggedStepId != targetStepId,
              let fromIdx = steps.firstIndex(where: { $0.id == draggedStepId }),
              let toIdx = steps.firstIndex(where: { $0.id == targetStepId }) else {
            return
        }
        withAnimation(StudioMotion.snappy) {
            steps.move(fromOffsets: IndexSet(integer: fromIdx), toOffset: toIdx > fromIdx ? toIdx + 1 : toIdx)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedStepId = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

// MARK: - Dashboard Picker Sheet

struct DashboardPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let dashboards: [DashboardSummary]
    let preferredDeviceIds: Set<String>
    let onPick: (DashboardSummary) -> Void

    @State private var query = ""
    @State private var onlyCompatible = false

    private var filtered: [DashboardSummary] {
        dashboards.filter { d in
            if onlyCompatible && !preferredDeviceIds.isEmpty {
                let shares = !Set(d.deviceIds).intersection(preferredDeviceIds).isEmpty || d.deviceIds.isEmpty
                if !shares { return false }
            }
            let q = query.trimmingCharacters(in: .whitespaces).lowercased()
            guard !q.isEmpty else { return true }
            return d.name.lowercased().contains(q) || d.subtitle.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Add Dashboard")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                if !preferredDeviceIds.isEmpty {
                    Toggle("Bound to display", isOn: $onlyCompatible)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.system(size: 11))
                }
                Button("Done") { dismiss() }
            }
            .padding(14)

            TextField("Search dashboards…", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

            Divider()

            List(filtered) { dash in
                Button {
                    onPick(dash)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        AuthenticatedImage(path: dash.thumbUrl, aspectRatio: CGFloat(dash.aspectRatio))
                            .frame(width: 64, height: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dash.name)
                                .font(.system(size: 13, weight: .semibold))
                            Text("\(dash.width)×\(dash.height) · \(dash.subtitle.isEmpty ? "Canvas" : dash.subtitle)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(StudioPalette.inkCycle)
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Lightweight FlowLayout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 600
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x + sz.width > maxW && x > 0 {
                x = 0
                y += lineH + spacing
                lineH = 0
            }
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
        return CGSize(width: maxW, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += lineH + spacing
                lineH = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
    }
}
