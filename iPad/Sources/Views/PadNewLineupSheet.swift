import SwiftUI

public struct PadNewLineupSheet: View {
    @Environment(PadAppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selectedDisplayId: String
    @State private var mode: WhenMode = .between
    @State private var startTime = "07:00"
    @State private var endTime = "22:00"
    @State private var intervalMinutes = 15
    @State private var selectedPageIds: [String] = []
    @State private var smartSync = true

    public init(defaultDisplayId: String? = nil) {
        _selectedDisplayId = State(initialValue: defaultDisplayId ?? "")
    }

    private var selectedDisplay: DisplayView? { appState.displayMap[selectedDisplayId] }
    private var quietHoursOverlap: String? {
        guard let pause = selectedDisplay?.pause else { return nil }
        return TimelineMath.quietHoursOverlapSummary(start: startTime, end: endTime, mode: mode, days: Array(0...6), pause: pause)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        TextField("e.g. Morning Brief, Evening Gallery", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 15))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Target Display").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        Picker("Display", selection: $selectedDisplayId) {
                            Text("Choose display…").tag("")
                            ForEach(appState.displays) { d in Text("\(d.name) (\(d.sizeLabel))").tag(d.id) }
                        }
                        .pickerStyle(.menu)
                        if let pause = selectedDisplay?.pause {
                            Label("Quiet hours on \(selectedDisplay?.name ?? "panel"): \(pause.label)", systemImage: "moon.zzz")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Schedule Style").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        Picker("Style", selection: $mode) {
                            Text("Rotation").tag(WhenMode.between)
                            Text("Daily").tag(WhenMode.at)
                            Text("Touch").tag(WhenMode.manual)
                        }
                        .pickerStyle(.segmented)

                        if mode != .manual {
                            FlowLayout(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(mode == .at ? "Push time" : "Start").font(.system(size: 11.5)).foregroundStyle(.secondary)
                                    TextField("07:00", text: $startTime)
                                        .textFieldStyle(.roundedBorder).font(.system(size: 14, design: .monospaced))
                                        .keyboardType(.numbersAndPunctuation).frame(width: 96)
                                }
                                if mode == .between {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("End").font(.system(size: 11.5)).foregroundStyle(.secondary)
                                        TextField("22:00", text: $endTime)
                                            .textFieldStyle(.roundedBorder).font(.system(size: 14, design: .monospaced))
                                            .keyboardType(.numbersAndPunctuation).frame(width: 96)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Every").font(.system(size: 11.5)).foregroundStyle(.secondary)
                                        Stepper("\(intervalMinutes)m", value: $intervalMinutes, in: 1...1440, step: 5).frame(width: 140)
                                    }
                                }
                            }

                            if mode == .between, let summary = TimelineMath.activeWindowSummary(start: startTime, end: endTime) {
                                Text(summary).font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(summary.contains("must differ") ? StudioPalette.inkError : .secondary)
                            }

                            let preview = EditableLineup(
                                id: "_preview", name: name.isEmpty ? "New Lineup" : name, enabled: true,
                                deviceIds: selectedDisplayId.isEmpty ? [] : [selectedDisplayId],
                                whenMode: mode, startTime: startTime, endTime: mode == .between ? endTime : "",
                                daysOfWeek: Array(0...6), advance: "timer", intervalMinutes: intervalMinutes,
                                steps: selectedPageIds.map { EditableStep(pageId: $0) }
                            )
                            PadTimelineBarView(
                                segments: TimelineMath.projectedSegments(for: preview, day: appState.selectedWeekdayIndex, colorIndex: 0),
                                pauses: TimelineMath.quietHoursSegments(for: selectedDisplay?.pause, on: appState.selectedWeekdayIndex),
                                showHourLabels: true,
                                rowHeight: 24
                            )

                            if let overlap = quietHoursOverlap, let pause = selectedDisplay?.pause {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "moon.zzz.fill").foregroundStyle(StudioPalette.inkInterval)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Overlaps quiet hours (\(pause.label))").font(.system(size: 12.5, weight: .semibold))
                                        Text("Active during \(overlap). Tesserae holds pushes during sleep.").font(.system(size: 11.5)).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.inkInterval.opacity(0.11)))
                            }

                            Toggle("Enable Smart Sync", isOn: $smartSync)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Dashboards (\(selectedPageIds.count) selected)").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.secondary)
                        let candidates = appState.dashboards.filter { !$0.missing && (selectedDisplayId.isEmpty || $0.deviceIds.contains(selectedDisplayId) || $0.deviceIds.isEmpty) }
                        ForEach(candidates) { dash in
                            let picked = selectedPageIds.contains(dash.id)
                            Button {
                                if picked { selectedPageIds.removeAll { $0 == dash.id } } else { selectedPageIds.append(dash.id) }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 18))
                                        .foregroundStyle(picked ? StudioPalette.inkCycle : .secondary)
                                    Text(dash.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                    Spacer()
                                    Text("\(dash.width)×\(dash.height)").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 11)
                                .background(RoundedRectangle(cornerRadius: 10).fill(picked ? StudioPalette.inkCycle.opacity(0.10) : StudioPalette.cardSurface))
                                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(picked ? StudioPalette.inkCycle.opacity(0.45) : StudioPalette.hairline, lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(StudioPalette.paperBackground)
            .navigationTitle("New Lineup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Stage") {
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let lineup = EditableLineup(
                            id: appState.uniqueLineupId(from: cleanName), isNew: true, name: cleanName, enabled: true,
                            deviceIds: selectedDisplayId.isEmpty ? [] : [selectedDisplayId],
                            whenMode: mode, startTime: mode == .manual ? "" : startTime, endTime: mode == .between ? endTime : "",
                            daysOfWeek: Array(0...6), advance: mode == .manual ? "manual" : "timer",
                            intervalMinutes: intervalMinutes, smartSync: mode == .manual ? false : smartSync,
                            steps: selectedPageIds.map { EditableStep(pageId: $0) }
                        )
                        appState.stageUpdate(lineup, toastMessage: "Staged new lineup \"\(cleanName)\"")
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedPageIds.isEmpty)
                }
            }
            .onAppear {
                if selectedDisplayId.isEmpty, let first = appState.displays.first { selectedDisplayId = first.id }
            }
        }
    }
}
