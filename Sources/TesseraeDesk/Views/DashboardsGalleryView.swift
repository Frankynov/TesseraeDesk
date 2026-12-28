import SwiftUI
import TesseraeCore

public struct DashboardsGalleryView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var filterDisplayId: String = "all"

    public init() {}

    private var filtered: [DashboardSummary] {
        appState.dashboards.filter { d in
            if filterDisplayId != "all" && !d.deviceIds.contains(filterDisplayId) { return false }
            let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
            guard !q.isEmpty else { return true }
            return d.name.lowercased().contains(q) || d.subtitle.lowercased().contains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Display", selection: $filterDisplayId) {
                    Text("All displays").tag("all")
                    ForEach(appState.displays) { d in
                        Text(d.name).tag(d.id)
                    }
                }
                .frame(width: 210)

                Spacer()
                if appState.isRefreshingLineups {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text(appState.dashboards.isEmpty ? "Loading dashboards…" : "Syncing…")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Text("\(filtered.count) dashboards")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)

            if filtered.isEmpty && (appState.isRefreshingLineups || appState.isLoadingLineups) {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading dashboards from Tesserae…")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                ContentUnavailableView(
                    "No Matching Dashboards",
                    systemImage: "rectangle.3.group",
                    description: Text(searchText.isEmpty ? "Click Refresh to fetch your dashboards from Tesserae." : "Try clearing your search or display filter.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let usageCounts: [String: Int] = {
                    var counts: [String: Int] = [:]
                    for lineup in appState.allLineups {
                        for pid in Set(lineup.steps.map(\.pageId)) {
                            counts[pid, default: 0] += 1
                        }
                    }
                    return counts
                }()
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 14)], spacing: 14) {
                        ForEach(filtered) { dash in
                            dashboardCard(dash, usedCount: usageCounts[dash.id] ?? 0)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 24)
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search dashboards…")
    }

    private func dashboardCard(_ dash: DashboardSummary, usedCount: Int) -> some View {
        return VStack(alignment: .leading, spacing: 10) {
            AuthenticatedImage(
                path: dash.thumbUrl,
                aspectRatio: CGFloat(dash.aspectRatio),
                placeholderTitle: dash.name
            )
            .frame(maxWidth: .infinity)
            .frame(height: 126)

            VStack(alignment: .leading, spacing: 3) {
                Text(dash.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text("\(dash.width)×\(dash.height)")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                    if dash.missing {
                        Text("Deleted").inkBadge(color: StudioPalette.inkError)
                    } else if usedCount > 0 {
                        Text("\(usedCount) lineup(s)").neutralTag()
                    }
                }

                if !dash.deviceIds.isEmpty {
                    Text(dash.deviceIds.map { appState.displayNamesMap[$0] ?? $0 }.joined(separator: ", "))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if !dash.missing {
                HStack(spacing: 6) {
                    Menu {
                        if !dash.deviceIds.isEmpty {
                            let targetNames = dash.deviceIds.map { appState.displayNamesMap[$0] ?? $0 }.joined(separator: ", ")
                            Section("Push to \(targetNames)") {
                                ForEach(SendHoldOption.allCases) { hold in
                                    Button(hold.displayName) {
                                        Task { await appState.pushDashboardNow(pageId: dash.id, pageName: dash.name, hold: hold) }
                                    }
                                }
                            }
                        }
                        if appState.hasMCPTokenConfigured && !appState.displays.isEmpty {
                            Section("Push to Any Panel (MCP)") {
                                ForEach(appState.displays) { panel in
                                    Button("\(panel.name) (\(panel.sizeLabel))") {
                                        Task { await appState.pushDashboardNow(pageId: dash.id, pageName: dash.name, targetDeviceIds: [panel.id]) }
                                    }
                                }
                            }
                        }
                        if dash.deviceIds.isEmpty && !appState.hasMCPTokenConfigured {
                            Text("Unbound dashboard — bind to a display or add an MCP token in Settings.")
                        }
                    } label: {
                        Label("Push", systemImage: "arrow.up.forward.square")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(StudioPalette.elevatedSurface))
                    .foregroundStyle(.primary)
                    .help("Push this dashboard straight to a panel (immediate, bypasses Deploy)")

                    Menu {
                        ForEach(appState.allLineups) { lineup in
                            Button("Add to \"\(lineup.name)\"") {
                                var copy = lineup
                                copy.steps.append(EditableStep(pageId: dash.id))
                                appState.stageUpdate(copy, toastMessage: "Added \"\(dash.name)\" to \"\(lineup.name)\"")
                            }
                        }
                    } label: {
                        Label("Lineup", systemImage: "plus")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(StudioPalette.elevatedSurface))
                    .foregroundStyle(.primary)
                    .help("Stage into an existing lineup")
                }
            }
        }
        .padding(12)
        .studioCard(cornerRadius: 10)
    }
}
