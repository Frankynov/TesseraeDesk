import SwiftUI

public struct PadDashboardsView: View {
    @Environment(PadAppState.self) private var appState
    @State private var searchText = ""
    @State private var filterDisplayId = "all"

    public init() {}

    private var filtered: [DashboardSummary] {
        appState.dashboards.filter { d in
            if filterDisplayId != "all" && !d.deviceIds.contains(filterDisplayId) { return false }
            let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
            return q.isEmpty || d.name.lowercased().contains(q) || d.subtitle.lowercased().contains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    searchBox
                    displayPicker
                    Spacer()
                    statusCount
                }
                VStack(alignment: .leading, spacing: 8) {
                    searchBox
                    HStack { displayPicker; Spacer(); statusCount }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            if filtered.isEmpty && (appState.isRefreshingLineups || appState.isLoadingLineups) {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading dashboards…").font(.system(size: 13.5)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                ContentUnavailableView("No Matching Dashboards", systemImage: "rectangle.3.group", description: Text("Pull down to refresh or clear your filters."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let usageCounts: [String: Int] = {
                    var counts: [String: Int] = [:]
                    for lineup in appState.allLineups {
                        for pid in Set(lineup.steps.map(\.pageId)) { counts[pid, default: 0] += 1 }
                    }
                    return counts
                }()
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 162, maximum: 280), spacing: 12)], spacing: 12) {
                        ForEach(filtered) { dash in
                            dashboardCard(dash, usedCount: usageCounts[dash.id] ?? 0)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 26)
                }
                .refreshable { await appState.refreshLineupsAndDashboards(keepLocalChanges: true) }
            }
        }
    }

    private var searchBox: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search dashboards…", text: $searchText).textFieldStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.cardSurface))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudioPalette.hairline, lineWidth: 0.8))
        .frame(maxWidth: 320)
    }

    private var displayPicker: some View {
        Picker("Display", selection: $filterDisplayId) {
            Text("All displays").tag("all")
            ForEach(appState.displays) { d in Text(d.name).tag(d.id) }
        }
        .pickerStyle(.menu)
    }

    private var statusCount: some View {
        HStack(spacing: 6) {
            if appState.isRefreshingLineups { ProgressView().controlSize(.mini) }
            Text("\(filtered.count) dashboards").font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private func dashboardCard(_ dash: DashboardSummary, usedCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PadAuthenticatedImage(path: dash.thumbUrl, aspectRatio: CGFloat(dash.aspectRatio), placeholderTitle: dash.name)
                .frame(maxWidth: .infinity)
                .frame(height: 124)

            VStack(alignment: .leading, spacing: 4) {
                Text(dash.name).font(.system(size: 13.5, weight: .bold, design: .rounded)).lineLimit(2)
                HStack(spacing: 6) {
                    Text("\(dash.width)×\(dash.height)").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                    if dash.missing { Text("DELETED").inkBadge(color: StudioPalette.inkError) }
                    else if usedCount > 0 { Text("\(usedCount) lineup(s)").inkBadge(color: StudioPalette.inkCycle) }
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
                        Label("Push", systemImage: "arrow.up.forward.square.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(StudioPalette.inkLive)
                            .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.inkLive.opacity(0.14)))
                    }

                    Menu {
                        ForEach(appState.allLineups) { lineup in
                            Button("Add to \"\(lineup.name)\"") {
                                var copy = lineup
                                copy.steps.append(EditableStep(pageId: dash.id))
                                appState.stageUpdate(copy, toastMessage: "Added \"\(dash.name)\" to \"\(lineup.name)\"")
                            }
                        }
                    } label: {
                        Label("Lineup", systemImage: "plus.rectangle.on.rectangle")
                            .font(.system(size: 11.5, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(RoundedRectangle(cornerRadius: 8).fill(StudioPalette.elevatedSurface))
                    }
                }
            }
        }
        .padding(12)
        .studioCard(cornerRadius: 15)
    }
}
