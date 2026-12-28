import SwiftUI

public struct PadLineupsView: View {
    @Environment(PadAppState.self) private var appState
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
            let matches: Bool = switch filter {
            case .all: true
            case .active: lineup.enabled
            case .paused: !lineup.enabled
            case .staged: appState.staging.changeKind(for: lineup.id) != nil
            case .conditional: lineup.totalConditionCount > 0
            }
            guard matches else { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return true }
            let dispMatch = lineup.deviceIds.contains { (appState.displayNamesMap[$0] ?? $0).lowercased().contains(q) }
            return lineup.name.lowercased().contains(q) || lineup.kindDisplayName.lowercased().contains(q) || dispMatch
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search lineups, displays…", text: $searchText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(StudioPalette.cardSurface))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(StudioPalette.hairline, lineWidth: 0.8))

                    if appState.isRefreshingLineups || appState.isLoadingLineups {
                        ProgressView().controlSize(.small)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(LineupFilter.allCases) { item in
                            Button {
                                filter = item
                            } label: {
                                Text(item.rawValue)
                                    .font(.system(size: 12.5, weight: filter == item ? .bold : .medium, design: .rounded))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(filter == item ? StudioPalette.inkCycle : StudioPalette.cardSurface))
                                    .foregroundStyle(filter == item ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(appState.staging.deletedIds).sorted(), id: \.self) { id in
                        if let orig = appState.staging.baseline[id] {
                            HStack(spacing: 10) {
                                StagedBadgeView(kind: .deleted)
                                Text(orig.name).strikethrough().foregroundStyle(.secondary)
                                Spacer()
                                Button("Undo") { appState.stageRestore(id: id) }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                            }
                            .padding(12)
                            .studioCard(cornerRadius: 12, tint: StudioPalette.inkError)
                        }
                    }

                    if filteredLineups.isEmpty && (appState.isLoadingLineups || appState.isRefreshingLineups) {
                        VStack(spacing: 12) {
                            ProgressView()
                            Text("Loading lineups from Tesserae…").font(.system(size: 13.5)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 220)
                    } else if filteredLineups.isEmpty {
                        ContentUnavailableView("No Matching Lineups", systemImage: "calendar.badge.exclamationmark", description: Text("Try clearing filters or create a new lineup."))
                            .frame(height: 220)
                    } else {
                        ForEach(filteredLineups) { lineup in
                            PadLineupRowCard(lineup: lineup)
                        }
                    }
                }
                .animation(StudioMotion.snappy, value: filteredLineups.map { "\($0.id):\($0.enabled)" })
                .padding(.horizontal, 18)
                .padding(.bottom, 26)
            }
            .refreshable {
                await appState.refreshLineupsAndDashboards(keepLocalChanges: true)
            }
        }
    }
}

public struct PadLineupRowCard: View {
    @Environment(PadAppState.self) private var appState
    public let lineup: EditableLineup

    public init(lineup: EditableLineup) {
        self.lineup = lineup
    }

    private var changeKind: ChangeKind? { appState.staging.changeKind(for: lineup.id) }
    private var kindColor: Color { StudioPalette.colorForKind(lineup.resolvedKind) }

    public var body: some View {
        let est = TimelineMath.estimatedRefreshesPerDay(for: lineup)
        let issues = appState.validationIssues.filter { $0.lineupId == lineup.id }

        VStack(alignment: .leading, spacing: 11) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    headerInfo(est: est, issues: issues)
                    Spacer()
                    actionButtons
                }
                VStack(alignment: .leading, spacing: 10) {
                    headerInfo(est: est, issues: issues)
                    actionButtons
                }
            }

            if !lineup.steps.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        stepPills
                        if lineup.whenMode != .manual { miniBar.frame(width: 170) }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        stepPills
                        if lineup.whenMode != .manual { miniBar }
                    }
                }
            }
        }
        .padding(14)
        .studioCard(cornerRadius: 15, isPending: changeKind != nil)
        .opacity(lineup.enabled ? 1.0 : 0.85)
    }

    private func headerInfo(est: Int, issues: [ValidationIssue]) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(kindColor.opacity(lineup.enabled ? 0.14 : 0.07))
                Image(systemName: StudioPalette.iconForKind(lineup.resolvedKind))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(lineup.enabled ? kindColor : StudioPalette.inkPaused)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 4) {
                FlowLayout(spacing: 6) {
                    Text(lineup.name)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(lineup.enabled ? .primary : .secondary)
                    Text(lineup.kindDisplayName).inkBadge(color: lineup.enabled ? kindColor : StudioPalette.inkPaused)
                    if let changeKind { StagedBadgeView(kind: changeKind) }
                    if lineup.totalConditionCount > 0 { Label("\(lineup.totalConditionCount)", systemImage: "checklist").inkBadge(color: StudioPalette.inkDaily) }
                    if lineup.smartSync { Text("Smart Sync").inkBadge(color: StudioPalette.inkLive) }
                    if !issues.isEmpty {
                        Image(systemName: issues.contains { $0.severity == .error } ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(issues.contains { $0.severity == .error } ? StudioPalette.inkError : StudioPalette.inkInterval)
                    }
                }

                let dispNames = lineup.deviceIds.map { appState.displayNamesMap[$0] ?? $0 }.joined(separator: ", ")
                Text("\(dispNames.isEmpty ? "Unassigned" : dispNames) · \(scheduleSummary)\(est > 0 ? " · ~\(est)/day" : "")")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var actionButtons: some View {
        FlowLayout(spacing: 8) {
            if changeKind != nil {
                Button("Revert") { appState.revertLineup(id: lineup.id) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if !lineup.isNew {
                Button {
                    Task { await appState.pushLineupNow(id: lineup.id) }
                } label: {
                    Label("Push", systemImage: "arrow.up.forward.square")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Button("Edit") { appState.editingLineup = lineup }
                .buttonStyle(.bordered)
                .controlSize(.small)

            Toggle("Enabled", isOn: Binding(
                get: { lineup.enabled },
                set: { _ in appState.stageToggleEnabled(id: lineup.id) }
            ))
            .labelsHidden()
            .fixedSize()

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
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        }
    }

    private var stepPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(lineup.steps.enumerated()), id: \.element.id) { idx, step in
                    let dashName = appState.dashboardMap[step.pageId]?.name ?? step.pageId
                    HStack(spacing: 4) {
                        Text("\(idx + 1)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.secondary)
                        Text(dashName).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                        if lineup.whenMode == .between && lineup.steps.count > 1 {
                            Text("\(step.effectiveDwell(defaultInterval: lineup.intervalMinutes))m").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                        }
                        if !step.conditions.isEmpty {
                            Image(systemName: "checklist").font(.system(size: 10)).foregroundStyle(StudioPalette.inkDaily)
                        }
                    }
                    .padding(.horizontal, 9).padding(.vertical, 4.5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(StudioPalette.elevatedSurface))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(StudioPalette.hairline, lineWidth: 0.6))
                }
            }
        }
    }

    private var miniBar: some View {
        let previewCopy: EditableLineup = { var c = lineup; c.enabled = true; return c }()
        return VStack(spacing: 2) {
            PadTimelineBarView(
                segments: TimelineMath.projectedSegments(for: previewCopy, day: appState.selectedWeekdayIndex, colorIndex: 0),
                rowHeight: 16
            )
            .opacity(lineup.enabled ? 1.0 : 0.30)
            HStack {
                Text("00:00"); Spacer(); Text(lineup.enabled ? "24h window" : "paused"); Spacer(); Text("24:00")
            }
            .font(.system(size: 9, design: .monospaced))
            .foregroundStyle(.tertiary)
        }
    }

    private var scheduleSummary: String {
        switch lineup.whenMode {
        case .manual: return "\(lineup.steps.count) page(s) · manual"
        case .at: return "Daily @ \(lineup.startTime)"
        case .between:
            let end = lineup.endTime.isEmpty ? "24:00" : lineup.endTime
            if lineup.steps.count > 1 {
                return "\(lineup.startTime)–\(end) · \(lineup.steps.count) steps · \(TimelineMath.formatDuration(lineup.totalCycleMinutes))"
            }
            return "\(lineup.startTime)–\(end) · every \(lineup.intervalMinutes)m"
        }
    }
}
