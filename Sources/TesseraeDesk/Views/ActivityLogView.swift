import SwiftUI
import AppKit
import TesseraeCore

public struct ActivityLogView: View {
    @Environment(AppState.self) private var appState
    @State private var selectedType = "all"
    @State private var expandedEventIds: Set<Int> = []
    @State private var copiedEventId: Int?
    private let types = ["all", "push", "renderer", "device", "scheduler", "conditions", "touch", "auth", "telemetry"]

    public init() {}

    private var filtered: [ServerEvent] {
        if selectedType == "all" { return appState.events }
        return appState.events.filter { $0.type.lowercased() == selectedType }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.sseConnected ? StudioPalette.inkLive : StudioPalette.inkPaused)
                        .frame(width: 7.5, height: 7.5)
                    Text(appState.sseConnected ? "Live stream connected" : "Waiting for stream…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    if appState.isRefreshingEvents {
                        ProgressView().controlSize(.mini)
                    }
                }
                Spacer()
                Picker("Type", selection: $selectedType) {
                    ForEach(types, id: \.self) { t in
                        Text(t.capitalized).tag(t)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 620)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)

            if filtered.isEmpty && appState.isRefreshingEvents {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading recent events from Tesserae…")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                ContentUnavailableView(
                    selectedType == "all" ? "No Events Yet" : "No \(selectedType.capitalized) Events",
                    systemImage: "waveform.path.ecg",
                    description: Text("Historical events load from Tesserae's /events log, and new pushes, renders, and condition checks stream in live.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filtered) { ev in
                    let isExpanded = expandedEventIds.contains(ev.id)
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            withAnimation(StudioMotion.snappy) {
                                if isExpanded {
                                    expandedEventIds.remove(ev.id)
                                } else {
                                    expandedEventIds.insert(ev.id)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.tertiary)
                                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                    .frame(width: 10)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ev.date, style: .time)
                                        .font(.system(size: 11).monospacedDigit())
                                    Text(ev.date.formatted(.dateTime.day().month(.abbreviated)))
                                        .font(.system(size: 10).monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                                .foregroundStyle(.secondary)
                                .frame(width: 68, alignment: .leading)

                                Text(ev.type.capitalized)
                                    .inkBadge(color: StudioPalette.colorForStatus(ev.status.isEmpty ? ev.type : ev.status))
                                    .frame(width: 88, alignment: .leading)

                                VStack(alignment: .leading, spacing: 2) {
                                    let targetName = appState.displayNamesMap[ev.target] ?? appState.dashboardMap[ev.target]?.name ?? ev.target
                                    HStack(spacing: 6) {
                                        Text(targetName.isEmpty ? ev.source : targetName)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        if !ev.status.isEmpty && ev.status != "ok" {
                                            Text(ev.status)
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                        }
                                        if !ev.conditionNotes.isEmpty {
                                            Text("\(ev.conditionNotes.count) rule(s)")
                                                .neutralTag()
                                        }
                                    }
                                    if let err = ev.error, !err.isEmpty {
                                        Text(err)
                                            .font(.system(size: 11))
                                            .foregroundStyle(StudioPalette.inkError)
                                    } else if !ev.extraSummary.isEmpty {
                                        Text(ev.extraSummary)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    } else if !ev.source.isEmpty && !targetName.isEmpty {
                                        Text(ev.source)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                Spacer()
                                if let dur = ev.durationS {
                                    Text(String(format: "%.2fs", dur))
                                        .font(.system(size: 11).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if isExpanded {
                            eventInspector(for: ev)
                                .padding(.leading, 22)
                                .padding(.top, 6)
                                .padding(.bottom, 8)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    @ViewBuilder
    private func eventInspector(for ev: ServerEvent) -> some View {
        let jsonText = ev.rawPayloadJSON.isEmpty ? Self.fallbackSummaryJSON(for: ev) : ev.rawPayloadJSON
        let isServerPayload = !ev.rawPayloadJSON.isEmpty

        VStack(alignment: .leading, spacing: 10) {
            if !ev.conditionNotes.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Condition Decision")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(Array(ev.conditionNotes.enumerated()), id: \.offset) { _, note in
                        let style = Self.conditionStyle(for: note)
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: style.icon)
                                .font(.system(size: 10.5))
                                .foregroundStyle(style.color)
                                .padding(.top, 1.5)
                            Text(note)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StudioPalette.elevatedSurface))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(isServerPayload ? "Raw Payload JSON" : "Event Summary JSON")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(jsonText, forType: .string)
                        copiedEventId = ev.id
                        let targetId = ev.id
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            if copiedEventId == targetId { copiedEventId = nil }
                        }
                    } label: {
                        Label(copiedEventId == ev.id ? "Copied" : "Copy JSON", systemImage: copiedEventId == ev.id ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .buttonStyle(.borderless)
                }

                ScrollView {
                    Text(jsonText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(8)
                }
                .frame(maxHeight: 220)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StudioPalette.elevatedSurface))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
            }
        }
    }

    private static func conditionStyle(for note: String) -> (icon: String, color: Color) {
        let lower = note.lowercased()
        if lower.hasPrefix("pass") || lower.contains(" passed") || lower.contains("true") || lower.contains(" matched") {
            return ("checkmark.circle.fill", StudioPalette.inkLive)
        }
        if lower.hasPrefix("fail") || lower.contains(" failed") || lower.contains("false") || lower.contains("skipped") {
            return ("xmark.circle.fill", StudioPalette.inkError)
        }
        return ("info.circle.fill", .secondary)
    }

    private static func fallbackSummaryJSON(for ev: ServerEvent) -> String {
        var obj: [String: Any] = [
            "id": ev.id,
            "type": ev.type,
            "timestamp": ev.timestamp,
            "iso": ISO8601DateFormatter().string(from: ev.date),
            "status": ev.status
        ]
        if !ev.source.isEmpty { obj["source"] = ev.source }
        if !ev.target.isEmpty { obj["target"] = ev.target }
        if let err = ev.error, !err.isEmpty { obj["error"] = err }
        if let dur = ev.durationS { obj["duration_s"] = dur }
        if !ev.extraSummary.isEmpty { obj["summary"] = ev.extraSummary }
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}
