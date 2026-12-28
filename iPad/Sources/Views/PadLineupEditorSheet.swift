import SwiftUI
import UniformTypeIdentifiers

public struct PadLineupEditorSheet: View {
    @Environment(PadAppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    nameAndStatusCard
                    displaysCard
                    scheduleCard
                    stepsCard
                    fallbackDashboardCard
                    advancedCard
                    if !draft.isNew { liveHardwareCard }
                    Button("Delete Lineup (Stage)", role: .destructive) {
                        appState.stageDelete(id: draft.id)
                        dismiss()
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.bordered)
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(StudioPalette.paperBackground)
            .navigationTitle("Edit Lineup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Stage") {
                        appState.stageUpdate(draft, toastMessage: "Staged edits for \"\(draft.name)\" — tap Deploy")
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showDashboardPicker) {
                PadDashboardPickerSheet(dashboards: compatibleDashboards, preferredDeviceIds: Set(draft.deviceIds)) { selected in
                    draft.steps.append(EditableStep(pageId: selected.id))
                }
                .environment(appState)
            }
        }
    }

    private var nameAndStatusCard: some View {
        HStack(spacing: 12) {
            Image(systemName: StudioPalette.iconForKind(draft.resolvedKind))
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(StudioPalette.colorForKind(draft.resolvedKind))
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.colorForKind(draft.resolvedKind).opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                TextField("Lineup Name", text: $draft.name)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Text("\(draft.kindDisplayName) · staged locally until Deploy")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Toggle("", isOn: $draft.enabled).labelsHidden()
        }
        .padding(16)
        .studioCard(cornerRadius: 15)
    }

    private var displaysCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Target Displays").font(.system(size: 14, weight: .bold, design: .rounded))
            FlowLayout(spacing: 8) {
                ForEach(appState.displays) { display in
                    let on = draft.deviceIds.contains(display.id)
                    Button {
                        if on { draft.deviceIds.removeAll { $0 == display.id } } else { draft.deviceIds.append(display.id) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? StudioPalette.inkCycle : .secondary)
                            Text(display.name).font(.system(size: 13.5, weight: .medium))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(Capsule().fill(on ? StudioPalette.inkCycle.opacity(0.14) : StudioPalette.elevatedSurface))
                        .overlay(Capsule().strokeBorder(on ? StudioPalette.inkCycle.opacity(0.55) : StudioPalette.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 15)
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Schedule & Timing").font(.system(size: 14, weight: .bold, design: .rounded))
                Spacer()
                if draft.whenMode != .manual {
                    Text("~\(TimelineMath.estimatedRefreshesPerDay(for: draft))/day")
                        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                }
            }

            Picker("When", selection: $draft.whenMode) {
                ForEach(WhenMode.allCases) { m in Text(m.displayName).tag(m) }
            }
            .pickerStyle(.segmented)
            .onChange(of: draft.whenMode) { _, mode in
                if mode == .manual { draft.advance = "manual" } else {
                    if draft.startTime.isEmpty { draft.startTime = mode == .at ? "07:00" : "00:00" }
                    if mode == .between && draft.endTime.isEmpty { draft.endTime = "24:00" }
                    if draft.advance == "manual" { draft.advance = "timer" }
                }
            }

            if draft.whenMode != .manual {
                FlowLayout(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.whenMode == .at ? "Push Time" : "Start").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                        TextField("07:00", text: $draft.startTime)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 15, design: .monospaced))
                            .keyboardType(.numbersAndPunctuation)
                            .frame(width: 100)
                    }
                    if draft.whenMode == .between {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("End").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                            TextField("24:00", text: $draft.endTime)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 15, design: .monospaced))
                                .keyboardType(.numbersAndPunctuation)
                                .frame(width: 100)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Interval").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                            Stepper("\(draft.intervalMinutes)m", value: $draft.intervalMinutes, in: 1...10_080, step: draft.intervalMinutes >= 60 ? 15 : 5)
                                .frame(width: 145)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Active Days").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                        Spacer()
                        Button("All") { draft.daysOfWeek = Array(0...6) }.font(.system(size: 12))
                        Button("Weekdays") { draft.daysOfWeek = Array(0...4) }.font(.system(size: 12))
                        Button("Weekends") { draft.daysOfWeek = [5, 6] }.font(.system(size: 12))
                    }
                    HStack(spacing: sizeClass == .compact ? 4 : 6) {
                        ForEach(0..<7, id: \.self) { day in
                            let on = draft.daysOfWeek.contains(day)
                            Button {
                                if on { draft.daysOfWeek.removeAll { $0 == day } } else { draft.daysOfWeek.append(day); draft.daysOfWeek.sort() }
                            } label: {
                                Text(sizeClass == .compact ? TimelineMath.weekdaySingle[day] : TimelineMath.weekdayAbbr[day])
                                    .font(.system(size: 12, weight: on ? .bold : .medium, design: .rounded))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(on ? StudioPalette.inkCycle : StudioPalette.elevatedSurface))
                                    .foregroundStyle(on ? .white : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if draft.whenMode == .between, let summary = TimelineMath.activeWindowSummary(start: draft.startTime, end: draft.endTime) {
                    Text(summary).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(summary.contains("must differ") ? StudioPalette.inkError : .secondary)
                }

                let previewDay = draft.daysOfWeek.first ?? appState.selectedWeekdayIndex
                let firstPause = draft.deviceIds.compactMap { appState.displayMap[$0]?.pause }.first
                PadTimelineBarView(
                    segments: TimelineMath.projectedSegments(for: draft, day: previewDay, colorIndex: 0),
                    pauses: TimelineMath.quietHoursSegments(for: firstPause, on: previewDay),
                    showHourLabels: true,
                    rowHeight: 26
                )

                ForEach(quietWarnings, id: \.0) { displayName, pauseLabel, overlap in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "moon.zzz.fill").foregroundStyle(StudioPalette.inkInterval)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Overlaps \(displayName)'s quiet hours (\(pauseLabel))").font(.system(size: 12, weight: .semibold))
                            Text("Active during \(overlap). Pushes are held then.").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(StudioPalette.inkInterval.opacity(0.11)))
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 15)
    }

    private var quietWarnings: [(String, String, String)] {
        draft.deviceIds.compactMap { deviceId in
            guard let pause = appState.displayMap[deviceId]?.pause,
                  let overlap = TimelineMath.quietHoursOverlapSummary(start: draft.startTime, end: draft.endTime, mode: draft.whenMode, days: draft.daysOfWeek, pause: pause) else { return nil }
            return (appState.displayNamesMap[deviceId] ?? deviceId, pause.label, overlap)
        }
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Dashboards (\(draft.steps.count))").font(.system(size: 14, weight: .bold, design: .rounded))
                if draft.whenMode == .between && draft.steps.count > 1 {
                    Text(TimelineMath.formatDuration(draft.totalCycleMinutes)).inkBadge(color: StudioPalette.inkCycle)
                }
                Spacer()
                Button { showDashboardPicker = true } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if draft.steps.isEmpty {
                Text("Add at least one dashboard to complete this lineup.").font(.system(size: 13)).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(draft.steps.enumerated()), id: \.element.id) { idx, step in
                        stepEditorRow(index: idx, step: step)
                            .opacity(draggedStepId == step.id ? 0.45 : 1.0)
                            .onDrag {
                                draggedStepId = step.id
                                return NSItemProvider(object: step.id.uuidString as NSString)
                            }
                            .onDrop(of: [.text], delegate: PadStepDropDelegate(targetStepId: step.id, steps: $draft.steps, draggedStepId: $draggedStepId))
                    }
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 15)
    }

    private func stepEditorRow(index idx: Int, step: EditableStep) -> some View {
        let dash = appState.dashboardMap[step.pageId]
        let isExpanded = expandedStepConditionId == step.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).frame(width: 20)
                PadAuthenticatedImage(path: dash?.thumbUrl, aspectRatio: CGFloat(dash?.aspectRatio ?? 1.6))
                    .frame(width: 56, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(idx + 1). \(dash?.name ?? step.pageId)")
                        .font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                    HStack(spacing: 6) {
                        if let dash { Text("\(dash.width)×\(dash.height)").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary) }
                        if !step.conditions.isEmpty { Text("\(step.conditions.count) rule(s)").inkBadge(color: StudioPalette.inkDaily) }
                    }
                }
                Spacer()
            }

            FlowLayout(spacing: 8) {
                if draft.whenMode == .between {
                    HStack(spacing: 4) {
                        Text("Dwell").font(.system(size: 12)).foregroundStyle(.secondary)
                        TextField("\(draft.intervalMinutes)", text: Binding(
                            get: { draft.steps[idx].dwellMinutes.map { "\($0)" } ?? "" },
                            set: { draft.steps[idx].dwellMinutes = Int($0.trimmingCharacters(in: .whitespaces)) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, design: .monospaced))
                        .keyboardType(.numberPad)
                        .frame(width: 54)
                        Text("m").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }

                Button {
                    guard idx > 0 else { return }
                    withAnimation(StudioMotion.snappy) { draft.steps.swapAt(idx, idx - 1) }
                } label: { Image(systemName: "arrow.up").frame(width: 30, height: 30) }
                .buttonStyle(.bordered).controlSize(.small).disabled(idx == 0)

                Button {
                    guard idx < draft.steps.count - 1 else { return }
                    withAnimation(StudioMotion.snappy) { draft.steps.swapAt(idx, idx + 1) }
                } label: { Image(systemName: "arrow.down").frame(width: 30, height: 30) }
                .buttonStyle(.bordered).controlSize(.small).disabled(idx == draft.steps.count - 1)

                Button {
                    withAnimation(StudioMotion.snappy) { expandedStepConditionId = isExpanded ? nil : step.id }
                } label: {
                    Label("Rules", systemImage: step.conditions.isEmpty ? "plus.circle" : "checklist")
                }
                .buttonStyle(.bordered).controlSize(.small)

                Button(role: .destructive) {
                    draft.steps.remove(at: idx)
                } label: { Image(systemName: "trash").frame(width: 30, height: 30) }
                .buttonStyle(.bordered).controlSize(.small)
            }

            if isExpanded {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    FlowLayout(spacing: 6) {
                        Button("+ Time") { draft.steps[idx].conditions.append(.timeWindow()) }.buttonStyle(.bordered).controlSize(.small)
                        Button("+ Sun") { draft.steps[idx].conditions.append(.sun(.isDay)) }.buttonStyle(.bordered).controlSize(.small)
                        Button("+ HA Entity") { draft.steps[idx].conditions.append(.haEntity()) }.buttonStyle(.bordered).controlSize(.small)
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
                                if testingStepId == step.id { ProgressView().controlSize(.mini) }
                                else { Label("Test Live", systemImage: "bolt.fill") }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(StudioPalette.inkDaily)
                            .controlSize(.small)
                        }
                    }

                    ForEach(Array(draft.steps[idx].conditions.enumerated()), id: \.element.id) { cIdx, _ in
                        PadConditionEditorRow(condition: $draft.steps[idx].conditions[cIdx], haEntities: appState.haEntities) {
                            draft.steps[idx].conditions.remove(at: cIdx)
                        }
                    }

                    if let res = conditionTestResult, res.stepId == step.id {
                        Text(res.text)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(res.passed ? StudioPalette.inkLive : StudioPalette.inkError)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8).fill((res.passed ? StudioPalette.inkLive : StudioPalette.inkError).opacity(0.09)))
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(StudioPalette.elevatedSurface))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
    }

    private var fallbackDashboardCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Fallback Dashboard").font(.system(size: 14, weight: .bold, design: .rounded))
                Text("MCP").inkBadge(color: appState.hasMCPTokenConfigured ? StudioPalette.inkLive : StudioPalette.inkPaused)
                Spacer()
            }
            Text("Shown automatically when no step's conditions pass.").font(.system(size: 12)).foregroundStyle(.secondary)
            Picker("Fallback Dashboard", selection: $draft.fallbackPageId) {
                Text("None (hold previous frame)").tag("")
                ForEach(compatibleDashboards) { d in Text("\(d.name) (\(d.width)×\(d.height))").tag(d.id) }
            }
            .pickerStyle(.menu)
            if !appState.hasMCPTokenConfigured && !draft.fallbackPageId.isEmpty {
                Label("Add an MCP Bearer token in Settings to deploy fallback changes.", systemImage: "key.horizontal.fill")
                    .font(.system(size: 11.5)).foregroundStyle(StudioPalette.inkInterval)
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 15)
    }

    private var advancedCard: some View {
        DisclosureGroup("Advanced Rules, Smart Sync & Priority", isExpanded: $showAdvanced) {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Step Mode", selection: $draft.advanceMode) {
                    ForEach(AdvanceMode.allCases) { m in Text(m.displayName).tag(m) }
                }
                FlowLayout(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Priority").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        TextField("0", value: $draft.priority, format: .number).textFieldStyle(.roundedBorder).frame(width: 90).keyboardType(.numbersAndPunctuation)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Min Hold (m)").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        TextField("5", value: $draft.minHoldMinutes, format: .number).textFieldStyle(.roundedBorder).frame(width: 90).keyboardType(.numberPad)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Home Timeout (m)").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        TextField("0", value: $draft.homeTimeoutMinutes, format: .number).textFieldStyle(.roundedBorder).frame(width: 90).keyboardType(.numberPad)
                    }
                }
                Toggle("Smart Sync (render right before wake)", isOn: $draft.smartSync)
                if draft.whenMode != .manual {
                    Toggle("Taps flip pages too", isOn: $draft.tapsFlip)
                }
            }
            .padding(.top, 10)
        }
        .font(.system(size: 14, weight: .bold, design: .rounded))
        .padding(16)
        .studioCard(cornerRadius: 15)
    }

    private var liveHardwareCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Live Hardware Actions").font(.system(size: 13.5, weight: .bold, design: .rounded))
            HStack(spacing: 10) {
                Button { Task { await appState.stepLineup(id: draft.id, direction: "prev") } } label: {
                    Label("Prev", systemImage: "backward.frame").frame(maxWidth: .infinity, minHeight: 36)
                }.buttonStyle(.bordered)
                Button { Task { await appState.stepLineup(id: draft.id, direction: "next") } } label: {
                    Label("Next", systemImage: "forward.frame").frame(maxWidth: .infinity, minHeight: 36)
                }.buttonStyle(.bordered)
                Button { Task { await appState.pushLineupNow(id: draft.id) } } label: {
                    Label("Push", systemImage: "arrow.up.forward.square.fill").frame(maxWidth: .infinity, minHeight: 36)
                }.buttonStyle(.borderedProminent).tint(StudioPalette.inkLive)
            }
        }
        .padding(14)
        .studioCard(cornerRadius: 15, tint: StudioPalette.inkLive)
    }
}

public struct PadConditionEditorRow: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("Kind", selection: $condition.sourceKind) {
                    ForEach(ConditionKind.allCases) { k in Text(k.displayName).tag(k) }
                }
                .onChange(of: condition.sourceKind) { _, newKind in
                    switch newKind {
                    case .timeWindow: condition.operatorName = "in"
                    case .sun: condition.operatorName = SunOperator.isDay.rawValue
                    case .haEntity: condition.operatorName = HAOperator.equals.rawValue
                    }
                }
                Spacer()
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(.secondary)
                }
            }

            switch condition.sourceKind {
            case .timeWindow:
                HStack(spacing: 8) {
                    TextField("08:00", text: $condition.startLocal).textFieldStyle(.roundedBorder).font(.system(size: 13.5, design: .monospaced)).keyboardType(.numbersAndPunctuation).frame(width: 82)
                    Text("to").foregroundStyle(.secondary)
                    TextField("22:00", text: $condition.endLocal).textFieldStyle(.roundedBorder).font(.system(size: 13.5, design: .monospaced)).keyboardType(.numbersAndPunctuation).frame(width: 82)
                }
                HStack(spacing: sizeClass == .compact ? 4 : 5) {
                    ForEach(0..<7, id: \.self) { day in
                        let effectiveDays = condition.daysOfWeek.isEmpty ? Array(0...6) : condition.daysOfWeek
                        let isOn = effectiveDays.contains(day)
                        Button {
                            var next = Set(effectiveDays)
                            if isOn { if next.count > 1 { next.remove(day) } } else { next.insert(day) }
                            condition.daysOfWeek = Array(next).sorted()
                        } label: {
                            Text(sizeClass == .compact ? TimelineMath.weekdaySingle[day] : TimelineMath.weekdayAbbr[day])
                                .font(.system(size: 11, weight: isOn ? .bold : .medium, design: .rounded))
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(RoundedRectangle(cornerRadius: 7).fill(isOn ? StudioPalette.inkCycle : StudioPalette.elevatedSurface))
                                .foregroundStyle(isOn ? .white : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 12) {
                    Button("All") { condition.daysOfWeek = Array(0...6) }.font(.system(size: 12))
                    Button("Weekdays") { condition.daysOfWeek = Array(0...4) }.font(.system(size: 12))
                    Button("Weekends") { condition.daysOfWeek = [5, 6] }.font(.system(size: 12))
                }

            case .sun:
                FlowLayout(spacing: 10) {
                    Picker("Sun", selection: $condition.operatorName) {
                        ForEach(SunOperator.allCases) { op in Text(op.displayName).tag(op.rawValue) }
                    }
                    HStack(spacing: 5) {
                        Text("Offset").font(.system(size: 12)).foregroundStyle(.secondary)
                        TextField("0", value: $condition.offsetMinutes, format: .number).textFieldStyle(.roundedBorder).frame(width: 64).keyboardType(.numbersAndPunctuation)
                        Text("m").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }

            case .haEntity:
                Button { showEntityPicker = true } label: {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        Text(condition.sourceId.isEmpty ? "Search HA entity…" : condition.sourceId)
                            .font(.system(size: 13, design: .monospaced)).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.elevatedSurface))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showEntityPicker) {
                    PadHAEntityPickerSheet(entities: haEntities, selectedId: $condition.sourceId)
                }

                FlowLayout(spacing: 8) {
                    Picker("Operator", selection: $condition.operatorName) {
                        ForEach(HAOperator.allCases) { op in Text(op.displayName).tag(op.rawValue) }
                    }
                    if HAOperator(rawValue: condition.operatorName)?.isNumeric == true {
                        TextField("0", value: $condition.numberValue, format: .number).textFieldStyle(.roundedBorder).frame(width: 84).keyboardType(.decimalPad)
                    } else {
                        TextField(condition.operatorName == "in" ? "a, b" : "value", text: $condition.textValue).textFieldStyle(.roundedBorder).frame(width: 120)
                    }
                    Picker("If down", selection: $condition.ifUnknown) {
                        Text("If down: Pass").tag("pass")
                        Text("If down: Fail").tag("fail")
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.cardSurface))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudioPalette.hairline, lineWidth: 0.6))
    }
}

private struct PadHAEntityPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let entities: [HAEntityOption]
    @Binding var selectedId: String
    @State private var query = ""
    @State private var selectedDomain = "all"

    private var domains: [String] { ["all"] + Array(Set(entities.map(\.domain).filter { !$0.isEmpty })).sorted() }
    private var filtered: [HAEntityOption] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entities.filter { ent in
            if selectedDomain != "all" && ent.domain != selectedDomain { return false }
            if q.isEmpty { return true }
            return ent.value.lowercased().contains(q) || ent.label.lowercased().contains(q) || ent.state.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if domains.count > 2 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(domains.prefix(14), id: \.self) { dom in
                                Button { selectedDomain = dom } label: {
                                    Text(dom == "all" ? "All" : dom.replacingOccurrences(of: "_", with: " "))
                                        .font(.system(size: 12, weight: selectedDomain == dom ? .bold : .medium, design: .rounded))
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(Capsule().fill(selectedDomain == dom ? StudioPalette.inkCycle : StudioPalette.elevatedSurface))
                                        .foregroundStyle(selectedDomain == dom ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
                List {
                    let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    if filtered.isEmpty && !clean.isEmpty {
                        Button("Use custom \"\(clean)\"") { selectedId = clean; dismiss() }
                    }
                    ForEach(filtered.prefix(200)) { ent in
                        Button {
                            selectedId = ent.value; dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ent.label).font(.system(size: 14, weight: selectedId == ent.value ? .bold : .medium))
                                    Text(ent.value).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !ent.state.isEmpty {
                                    Text(ent.state).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search \(entities.count) entities…")
            .navigationTitle("Pick HA Entity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

private struct PadDashboardPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let dashboards: [DashboardSummary]
    let preferredDeviceIds: Set<String>
    let onPick: (DashboardSummary) -> Void
    @State private var query = ""
    @State private var onlyCompatible = false

    private var filtered: [DashboardSummary] {
        dashboards.filter { d in
            if onlyCompatible && !preferredDeviceIds.isEmpty {
                if Set(d.deviceIds).intersection(preferredDeviceIds).isEmpty && !d.deviceIds.isEmpty { return false }
            }
            let q = query.trimmingCharacters(in: .whitespaces).lowercased()
            return q.isEmpty || d.name.lowercased().contains(q) || d.subtitle.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { dash in
                Button {
                    onPick(dash); dismiss()
                } label: {
                    HStack(spacing: 12) {
                        PadAuthenticatedImage(path: dash.thumbUrl, aspectRatio: CGFloat(dash.aspectRatio))
                            .frame(width: 68, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dash.name).font(.system(size: 14.5, weight: .semibold))
                            Text("\(dash.width)×\(dash.height) · \(dash.subtitle.isEmpty ? "Canvas" : dash.subtitle)")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").foregroundStyle(StudioPalette.inkCycle)
                    }
                }
            }
            .searchable(text: $query, prompt: "Search dashboards…")
            .navigationTitle("Add Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if !preferredDeviceIds.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Toggle("Bound", isOn: $onlyCompatible)
                    }
                }
            }
        }
    }
}

private struct PadStepDropDelegate: DropDelegate {
    let targetStepId: UUID
    @Binding var steps: [EditableStep]
    @Binding var draggedStepId: UUID?

    func dropEntered(info: DropInfo) {
        guard let draggedStepId, draggedStepId != targetStepId,
              let fromIdx = steps.firstIndex(where: { $0.id == draggedStepId }),
              let toIdx = steps.firstIndex(where: { $0.id == targetStepId }) else { return }
        withAnimation(StudioMotion.snappy) {
            steps.move(fromOffsets: IndexSet(integer: fromIdx), toOffset: toIdx > fromIdx ? toIdx + 1 : toIdx)
        }
    }
    func performDrop(info: DropInfo) -> Bool { draggedStepId = nil; return true }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
}
