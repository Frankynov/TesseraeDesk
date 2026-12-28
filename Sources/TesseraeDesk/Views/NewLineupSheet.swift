import SwiftUI
import TesseraeCore

public struct NewLineupSheet: View {
    @Environment(AppState.self) private var appState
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

    private var selectedDisplay: DisplayView? {
        appState.displayMap[selectedDisplayId]
    }

    private var quietHoursOverlap: String? {
        guard let pause = selectedDisplay?.pause else { return nil }
        return TimelineMath.quietHoursOverlapSummary(
            start: startTime,
            end: endTime,
            mode: mode,
            days: Array(0...6),
            pause: pause
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("New Lineup")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("Cancel") { dismiss() }
            }
            .padding(18)
            .background(StudioPalette.cardSurface)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                        TextField("e.g. Morning Brief, Evening Gallery", text: $name)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Target Display").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                        Picker("Display", selection: $selectedDisplayId) {
                            Text("Choose display…").tag("")
                            ForEach(appState.displays) { d in
                                Text("\(d.name) (\(d.sizeLabel))").tag(d.id)
                            }
                        }
                        .labelsHidden()
                        if let pause = selectedDisplay?.pause {
                            Label("Quiet hours on \(selectedDisplay?.name ?? "panel"): \(pause.label)", systemImage: "moon.zzz")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Schedule Style").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                        Picker("", selection: $mode) {
                            Text("Rotation / Interval").tag(WhenMode.between)
                            Text("Daily Push").tag(WhenMode.at)
                            Text("Touch Deck").tag(WhenMode.manual)
                        }
                        .pickerStyle(.segmented)

                        if mode != .manual {
                            HStack(alignment: .bottom, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(mode == .at ? "Push time" : "Start")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    TextField("07:00", text: $startTime)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 12.5, design: .monospaced))
                                        .frame(width: 85)
                                }
                                if mode == .between {
                                    Text("to")
                                        .foregroundStyle(.secondary)
                                        .padding(.bottom, 5)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("End")
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                        TextField("22:00", text: $endTime)
                                            .textFieldStyle(.roundedBorder)
                                            .font(.system(size: 12.5, design: .monospaced))
                                            .frame(width: 85)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Every")
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                        Stepper("\(intervalMinutes)m", value: $intervalMinutes, in: 1...1440, step: 5)
                                            .frame(width: 110)
                                    }
                                }
                                Spacer()
                            }

                            if mode == .between, let summary = TimelineMath.activeWindowSummary(start: startTime, end: endTime) {
                                Text(summary)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(summary.contains("must differ") ? StudioPalette.inkError : .secondary)
                            }

                            // Live 24-hour preview showing both active schedule and device quiet hours
                            let previewLineup = EditableLineup(
                                id: "_preview",
                                name: name.isEmpty ? "New Lineup" : name,
                                enabled: true,
                                deviceIds: selectedDisplayId.isEmpty ? [] : [selectedDisplayId],
                                whenMode: mode,
                                startTime: startTime,
                                endTime: mode == .between ? endTime : "",
                                daysOfWeek: Array(0...6),
                                advance: "timer",
                                intervalMinutes: intervalMinutes,
                                steps: selectedPageIds.map { EditableStep(pageId: $0) }
                            )
                            let previewDay = appState.selectedWeekdayIndex
                            TimelineBarView(
                                segments: TimelineMath.projectedSegments(for: previewLineup, day: previewDay, colorIndex: 0),
                                pauses: TimelineMath.quietHoursSegments(for: selectedDisplay?.pause, on: previewDay),
                                showHourLabels: true,
                                rowHeight: 22
                            )

                            if let overlap = quietHoursOverlap, let pause = selectedDisplay?.pause {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "moon.zzz.fill")
                                        .foregroundStyle(StudioPalette.inkInterval)
                                        .padding(.top, 1)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Overlaps \(selectedDisplay?.name ?? "display")'s quiet hours (\(pause.label))")
                                            .font(.system(size: 12, weight: .semibold))
                                        Text("Active time overlaps sleep during \(overlap). Tesserae will hold pushes during quiet hours.")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(StudioPalette.inkInterval.opacity(0.11))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(StudioPalette.inkInterval.opacity(0.38), lineWidth: 0.9)
                                )
                            }

                            Toggle("Enable Smart Sync", isOn: $smartSync)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Dashboards (\(selectedPageIds.count) selected)").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                        let candidates = appState.dashboards.filter { d in
                            !d.missing && (selectedDisplayId.isEmpty || d.deviceIds.contains(selectedDisplayId) || d.deviceIds.isEmpty)
                        }
                        VStack(spacing: 6) {
                            ForEach(candidates) { dash in
                                let picked = selectedPageIds.contains(dash.id)
                                Button {
                                    if picked {
                                        selectedPageIds.removeAll { $0 == dash.id }
                                    } else {
                                        selectedPageIds.append(dash.id)
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(picked ? StudioPalette.inkCycle : .secondary)
                                        Text(dash.name)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(dash.width)×\(dash.height)")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(picked ? StudioPalette.inkCycle.opacity(0.10) : StudioPalette.cardSurface))
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(picked ? StudioPalette.inkCycle.opacity(0.45) : StudioPalette.hairline, lineWidth: 0.7))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(18)
            }

            Divider()

            HStack {
                Text("Staged locally until you press Deploy.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let id = appState.uniqueLineupId(from: cleanName)
                    let lineup = EditableLineup(
                        id: id,
                        isNew: true,
                        name: cleanName,
                        enabled: true,
                        deviceIds: selectedDisplayId.isEmpty ? [] : [selectedDisplayId],
                        whenMode: mode,
                        startTime: mode == .manual ? "" : startTime,
                        endTime: mode == .between ? endTime : "",
                        daysOfWeek: Array(0...6),
                        advance: mode == .manual ? "manual" : "timer",
                        intervalMinutes: intervalMinutes,
                        smartSync: mode == .manual ? false : smartSync,
                        steps: selectedPageIds.map { EditableStep(pageId: $0) }
                    )
                    appState.stageUpdate(lineup, toastMessage: "Staged new lineup \"\(cleanName)\"")
                    dismiss()
                } label: {
                    Label("Stage New Lineup", systemImage: "plus.circle.fill")
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedPageIds.isEmpty)
            }
            .padding(16)
            .background(StudioPalette.cardSurface)
        }
        .background(StudioPalette.paperBackground)
        .onAppear {
            if selectedDisplayId.isEmpty, let first = appState.displays.first {
                selectedDisplayId = first.id
            }
        }
    }
}
