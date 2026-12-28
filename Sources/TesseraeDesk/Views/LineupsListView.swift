import SwiftUI
import TesseraeCore

public struct LineupsListView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var filter: LineupFilter = .all

    enum LineupFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case active = "Active"
        case paused = "Paused"
        case staged = "Staged"
        case conditional = "With Rules"

        var id: String { rawValue }
    }

    public init() {}

    private var filteredLineups: [EditableLineup] {
        appState.allLineups.filter { lineup in
            let matchesFilter: Bool = switch filter {
            case .all: true
            case .active: lineup.enabled
            case .paused: !lineup.enabled
            case .staged: appState.staging.changeKind(for: lineup.id) != nil
            case .conditional: lineup.totalConditionCount > 0
            }
            guard matchesFilter else { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return true }
            let dispMatch = lineup.deviceIds.contains { (appState.displayNamesMap[$0] ?? $0).lowercased().contains(q) }
            return lineup.name.lowercased().contains(q) || lineup.kindDisplayName.lowercased().contains(q) || dispMatch
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Filter", selection: $filter) {
                    ForEach(LineupFilter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 380)

                Spacer()

                if appState.isRefreshingLineups || appState.isLoadingLineups {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text(appState.allLineups.isEmpty ? "Loading lineups…" : "Syncing…")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Button {
                    appState.newLineupDefaultDisplayId = nil
                    appState.showNewLineupSheet = true
                } label: {
                    Label("New Lineup", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    // Pending deletion banner cards (undoable before Deploy)
                    ForEach(Array(appState.staging.deletedIds).sorted(), id: \.self) { id in
                        if let orig = appState.staging.baseline[id] {
                            HStack(spacing: 12) {
                                StagedBadgeView(kind: .deleted)
                                Text(orig.name)
                                    .strikethrough()
                                    .foregroundStyle(.secondary)
                                Text("Will be removed on Deploy")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Undo Delete") {
                                    appState.stageRestore(id: id)
                                }
                                .controlSize(.small)
                            }
                            .padding(12)
                            .studioCard(cornerRadius: 12, tint: StudioPalette.inkError)
                        }
                    }

                    if filteredLineups.isEmpty && (appState.isLoadingLineups || appState.isRefreshingLineups) {
                        VStack(spacing: 12) {
                            ProgressView()
                            Text("Loading lineups from Tesserae…")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 220)
                    } else if filteredLineups.isEmpty {
                        ContentUnavailableView(
                            "No Matching Lineups",
                            systemImage: "calendar.badge.exclamationmark",
                            description: Text("Try clearing filters or create a new lineup.")
                        )
                        .frame(height: 220)
                    } else {
                        ForEach(filteredLineups) { lineup in
                            LineupRowCard(lineup: lineup)
                        }
                    }
                }
                .animation(StudioMotion.snappy, value: filteredLineups.map { "\($0.id):\($0.enabled)" })
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
            }
        }
        .searchable(text: $searchText, prompt: "Search lineups, displays, kinds…")
    }
}

// MARK: - Reusable Lineup Row Card

public struct LineupRowCard: View {
    @Environment(AppState.self) private var appState
    public let lineup: EditableLineup

    public init(lineup: EditableLineup) {
        self.lineup = lineup
    }

    private var changeKind: ChangeKind? {
        appState.staging.changeKind(for: lineup.id)
    }

    private var kindColor: Color {
        StudioPalette.colorForKind(lineup.resolvedKind)
    }

    public var body: some View {
        let est = TimelineMath.estimatedRefreshesPerDay(for: lineup)
        let issues = appState.validationIssues.filter { $0.lineupId == lineup.id }

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: StudioPalette.iconForKind(lineup.resolvedKind))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(lineup.enabled ? Color.secondary : Color.secondary.opacity(0.5))
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(lineup.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(lineup.enabled ? .primary : .secondary)
                        Text(lineup.kindDisplayName)
                            .neutralTag()
                        if let changeKind {
                            StagedBadgeView(kind: changeKind)
                        }
                        if lineup.totalConditionCount > 0 {
                            Label("\(lineup.totalConditionCount)", systemImage: "checklist")
                                .neutralTag()
                        }
                        if lineup.smartSync {
                            Text("Smart Sync").neutralTag()
                        }
                        if lineup.advanceMode == .priority {
                            Text("Priority").neutralTag()
                        }
                        if !issues.isEmpty {
                            let hasErr = issues.contains { $0.severity == .error }
                            Image(systemName: hasErr ? "exclamationmark.octagon" : "exclamationmark.triangle")
                                .foregroundStyle(hasErr ? StudioPalette.inkError : StudioPalette.inkInterval)
                                .help(issues.map(\.title).joined(separator: "\n"))
                        }
                    }

                    HStack(spacing: 8) {
                        let dispNames = lineup.deviceIds.map { appState.displayNamesMap[$0] ?? $0 }.joined(separator: ", ")
                        Label(dispNames.isEmpty ? "Unassigned" : dispNames, systemImage: "display")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Text("·").foregroundStyle(.tertiary)
                        Text(scheduleSummary)
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                        if est > 0 {
                            Text("·").foregroundStyle(.tertiary)
                            Text("~\(est)/day")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        if lineup.daysOfWeek.sorted() != Array(0...6) && lineup.whenMode != .manual {
                            Text("·").foregroundStyle(.tertiary)
                            Text(TimelineMath.formatDays(lineup.daysOfWeek))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                // Action controls
                HStack(spacing: 8) {
                    if changeKind != nil {
                        Button("Revert") {
                            appState.revertLineup(id: lineup.id)
                        }
                        .controlSize(.small)
                    }

                    if !lineup.isNew {
                        Button {
                            Task { await appState.pushLineupNow(id: lineup.id) }
                        } label: {
                            Label("Push", systemImage: "arrow.up.forward.square")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .controlSize(.small)
                        .help("Push this lineup to its display immediately (acts right away, bypasses Deploy)")
                    }

                    Button("Edit") {
                        appState.editingLineup = lineup
                    }
                    .controlSize(.small)

                    Toggle("", isOn: Binding(
                        get: { lineup.enabled },
                        set: { _ in appState.stageToggleEnabled(id: lineup.id) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .help(lineup.enabled ? "Stage pause (apply via Deploy)" : "Stage enable (apply via Deploy)")

                    Menu {
                        Button("Edit Lineup…") { appState.editingLineup = lineup }
                        Button("Duplicate (paused)") { appState.stageDuplicate(id: lineup.id) }
                        if !lineup.isNew {
                            Divider()
                            Button("Push Now") { Task { await appState.pushLineupNow(id: lineup.id) } }
                            Button("Next Step") { Task { await appState.stepLineup(id: lineup.id, direction: "next") } }
                            Button("Previous Step") { Task { await appState.stepLineup(id: lineup.id, direction: "prev") } }
                        }
                        Divider()
                        Button("Stage Delete", role: .destructive) { appState.stageDelete(id: lineup.id) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24, height: 22)
                    .help("More actions (duplicate, step, delete)")
                }
            }

            // Mini sequence pills + 24h bar preview
            if !lineup.steps.isEmpty {
                HStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(lineup.steps.enumerated()), id: \.element.id) { idx, step in
                                let dashName = appState.dashboardMap[step.pageId]?.name ?? step.pageId
                                HStack(spacing: 4) {
                                    Text("\(idx + 1)")
                                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    Text(dashName)
                                        .font(.system(size: 11, weight: .medium))
                                        .lineLimit(1)
                                    if lineup.whenMode == .between && lineup.steps.count > 1 {
                                        Text("\(step.effectiveDwell(defaultInterval: lineup.intervalMinutes))m")
                                            .font(.system(size: 10).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    if !step.conditions.isEmpty {
                                        Image(systemName: "checklist")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(RoundedRectangle(cornerRadius: 6).fill(StudioPalette.elevatedSurface))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(StudioPalette.hairline, lineWidth: 0.6))
                            }
                        }
                    }

                    if lineup.whenMode != .manual {
                        // Always show the lineup's scheduled window (dimmed when paused so it never looks like a broken empty track)
                        let previewCopy: EditableLineup = {
                            var c = lineup
                            c.enabled = true
                            return c
                        }()
                        VStack(spacing: 2) {
                            TimelineBarView(
                                segments: TimelineMath.projectedSegments(
                                    for: previewCopy,
                                    day: appState.selectedWeekdayIndex,
                                    colorIndex: 0
                                ),
                                rowHeight: 14
                            )
                            .opacity(lineup.enabled ? 1.0 : 0.30)
                            HStack {
                                Text("00:00")
                                Spacer()
                                Text(lineup.enabled ? "24h window" : "paused")
                                Spacer()
                                Text("24:00")
                            }
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(.tertiary)
                        }
                        .frame(width: 158)
                        .help(lineup.enabled ? "Active 24-hour window" : "Scheduled 24-hour window (currently paused)")
                    }
                }
            }
        }
        .padding(14)
        .studioCard(cornerRadius: 14, isPending: changeKind != nil)
        .opacity(lineup.enabled ? 1.0 : 0.84)
    }

    private var scheduleSummary: String {
        switch lineup.whenMode {
        case .manual:
            return "\(lineup.steps.count) page(s) · manual"
        case .at:
            return "Daily @ \(lineup.startTime)"
        case .between:
            let end = lineup.endTime.isEmpty ? "24:00" : lineup.endTime
            if lineup.steps.count > 1 {
                return "\(lineup.startTime)–\(end) · \(lineup.steps.count) steps · \(TimelineMath.formatDuration(lineup.totalCycleMinutes)) cycle"
            }
            return "\(lineup.startTime)–\(end) · every \(lineup.intervalMinutes)m"
        }
    }
}
