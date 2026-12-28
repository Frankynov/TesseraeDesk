import SwiftUI
import UIKit

public struct PadActivityLogView: View {
    @Environment(PadAppState.self) private var appState
    @State private var selectedType = "all"
    @State private var expandedEventIds: Set<Int> = []
    @State private var copiedEventId: Int?
    private let types = ["all", "push", "renderer", "device", "scheduler", "conditions", "touch", "auth", "telemetry"]

    public init() {}

    private var filtered: [ServerEvent] {
        selectedType == "all" ? appState.events : appState.events.filter { $0.type.lowercased() == selectedType }
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle().fill(appState.sseConnected ? StudioPalette.inkLive : StudioPalette.inkPaused).frame(width: 8, height: 8)
                    Text(appState.sseConnected ? "Live stream connected" : "Waiting for stream…")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.secondary)
                    if appState.isRefreshingEvents { ProgressView().controlSize(.mini) }
                    Spacer()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(types, id: \.self) { t in
                            Button { selectedType = t } label: {
                                Text(t.capitalized)
                                    .font(.system(size: 12, weight: selectedType == t ? .bold : .medium, design: .rounded))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .background(Capsule().fill(selectedType == t ? StudioPalette.inkCycle : StudioPalette.cardSurface))
                                    .foregroundStyle(selectedType == t ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            if filtered.isEmpty && appState.isRefreshingEvents {
                VStack(spacing: 12) { ProgressView(); Text("Loading recent events…").foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                ContentUnavailableView("No Events Yet", systemImage: "waveform.path.ecg", description: Text("Pull down to reload events from Tesserae."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filtered) { ev in
                    let isExpanded = expandedEventIds.contains(ev.id)
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation(StudioMotion.snappy) {
                                if isExpanded { expandedEventIds.remove(ev.id) } else { expandedEventIds.insert(ev.id) }
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.tertiary)
                                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ev.date, style: .time).font(.system(size: 12, design: .monospaced))
                                    Text(ev.date.formatted(.dateTime.day().month(.abbreviated))).font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary)
                                }
                                .foregroundStyle(.secondary)
                                .frame(width: 72, alignment: .leading)

                                VStack(alignment: .leading, spacing: 3) {
                                    FlowLayout(spacing: 6) {
                                        Text(ev.type.uppercased()).inkBadge(color: StudioPalette.colorForStatus(ev.status.isEmpty ? ev.type : ev.status))
                                        let targetName = appState.displayNamesMap[ev.target] ?? appState.dashboardMap[ev.target]?.name ?? ev.target
                                        Text(targetName.isEmpty ? ev.source : targetName).font(.system(size: 13.5, weight: .semibold))
                                        if !ev.conditionNotes.isEmpty {
                                            Text("\(ev.conditionNotes.count) rule(s)").inkBadge(color: StudioPalette.inkCycle)
                                        }
                                    }
                                    if let err = ev.error, !err.isEmpty {
                                        Text(err).font(.system(size: 12)).foregroundStyle(StudioPalette.inkError)
                                    } else if !ev.extraSummary.isEmpty {
                                        Text(ev.extraSummary).font(.system(size: 11.5)).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if let dur = ev.durationS {
                                    Text(String(format: "%.2fs", dur)).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if isExpanded {
                            inspector(for: ev)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.insetGrouped)
                .refreshable { await appState.refreshEvents() }
            }
        }
    }

    @ViewBuilder
    private func inspector(for ev: ServerEvent) -> some View {
        let jsonText = ev.rawPayloadJSON.isEmpty ? fallbackSummaryJSON(for: ev) : ev.rawPayloadJSON
        VStack(alignment: .leading, spacing: 8) {
            if !ev.conditionNotes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Condition Decision").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    ForEach(Array(ev.conditionNotes.enumerated()), id: \.offset) { _, note in
                        Text(note).font(.system(size: 11.5, design: .monospaced))
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.elevatedSurface))
            }

            HStack {
                Text(ev.rawPayloadJSON.isEmpty ? "Event Summary JSON" : "Raw Payload JSON")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = jsonText
                    copiedEventId = ev.id
                    let target = ev.id
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        if copiedEventId == target { copiedEventId = nil }
                    }
                } label: {
                    Label(copiedEventId == ev.id ? "Copied" : "Copy JSON", systemImage: copiedEventId == ev.id ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            ScrollView {
                Text(jsonText).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
            .frame(maxHeight: 200)
            .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.elevatedSurface))
        }
    }

    private func fallbackSummaryJSON(for ev: ServerEvent) -> String {
        var obj: [String: Any] = ["id": ev.id, "type": ev.type, "timestamp": ev.timestamp, "iso": ISO8601DateFormatter().string(from: ev.date), "status": ev.status]
        if !ev.source.isEmpty { obj["source"] = ev.source }
        if !ev.target.isEmpty { obj["target"] = ev.target }
        if let err = ev.error, !err.isEmpty { obj["error"] = err }
        if let dur = ev.durationS { obj["duration_s"] = dur }
        if !ev.extraSummary.isEmpty { obj["summary"] = ev.extraSummary }
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }
}
