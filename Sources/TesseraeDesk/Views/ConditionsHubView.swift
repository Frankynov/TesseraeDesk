import SwiftUI
import TesseraeCore

public struct ConditionsHubView: View {
    @Environment(AppState.self) private var appState
    @State private var sandboxConditions: [LineupCondition] = [.sun(.isDay)]
    @State private var sandboxResult: ConditionTestResponse?
    @State private var sandboxError: String?
    @State private var isTesting = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerBanner
                quickTemplatesCard
                liveTesterCard
                lineupsWithRulesSection
            }
            .padding(22)
        }
    }

    private var headerBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checklist")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text("Rules & Conditional Scheduling")
                    .font(.system(size: 16, weight: .semibold))
                Text("Gate any dashboard step with Home Assistant entity states, local time windows, or sunrise/sunset offsets — all conditions on a step are AND'd.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if appState.isRefreshingEntities {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text("Syncing HA entities…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var quickTemplatesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Starter Rule Templates")
                .font(.system(size: 13.5, weight: .semibold))
            Text("Choose a template to load it into the tester below, or attach it to any lineup step.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                templateButton("Daytime Only", sub: "sun.is_day", icon: "sun.max") {
                    sandboxConditions = [.sun(.isDay)]
                }
                templateButton("Evening Brief", sub: "18:00–23:00", icon: "moon.stars") {
                    sandboxConditions = [.timeWindow(start: "18:00", end: "23:00")]
                }
                templateButton("After Sunset", sub: "offset -15m", icon: "sunset") {
                    sandboxConditions = [.sun(.afterSunset, offsetMinutes: -15)]
                }
                templateButton("Home Presence", sub: "person == home", icon: "house") {
                    let firstPerson = appState.haEntities.first(where: { $0.domain == "person" })?.value ?? "person.home"
                    sandboxConditions = [.haEntity(firstPerson, op: .equals, value: "home")]
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 10)
    }

    private func templateButton(_ title: String, sub: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(sub)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StudioPalette.elevatedSurface))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(StudioPalette.hairline, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    private var liveTesterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Live Condition Tester")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button("+ Time") { sandboxConditions.append(.timeWindow()) }.controlSize(.small)
                Button("+ Sun") { sandboxConditions.append(.sun(.isDay)) }.controlSize(.small)
                Button("+ HA Entity") { sandboxConditions.append(.haEntity()) }.controlSize(.small)
                Button {
                    Task {
                        isTesting = true
                        sandboxError = nil
                        sandboxResult = nil
                        let res = await appState.testConditionsLive(sandboxConditions)
                        isTesting = false
                        switch res {
                        case .success(let r): sandboxResult = r
                        case .failure(let e): sandboxError = e.localizedDescription
                        }
                    }
                } label: {
                    if isTesting {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Test Against Tesserae", systemImage: "play")
                            .fontWeight(.medium)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(sandboxConditions.isEmpty || isTesting)
            }

            ForEach(Array(sandboxConditions.enumerated()), id: \.element.id) { idx, _ in
                ConditionEditorRow(condition: $sandboxConditions[idx], haEntities: appState.haEntities) {
                    sandboxConditions.remove(at: idx)
                }
            }

            if let res = sandboxResult {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: res.allPassed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(res.allPassed ? StudioPalette.inkLive : StudioPalette.inkError)
                        Text(res.allPassed ? "All conditions passed" : "Blocked — condition not met")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(res.allPassed ? StudioPalette.inkLive : StudioPalette.inkError)
                    }
                    ForEach(res.results) { item in
                        HStack(spacing: 8) {
                            Text(item.passed ? "Pass" : "Fail")
                                .inkBadge(color: item.passed ? StudioPalette.inkLive : StudioPalette.inkError, filled: true)
                            Text(item.observed)
                                .font(.system(size: 11.5, design: .monospaced))
                            if !item.reason.isEmpty {
                                Text("· \(item.reason)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill((res.allPassed ? StudioPalette.inkLive : StudioPalette.inkError).opacity(0.08)))
            } else if let err = sandboxError {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundStyle(StudioPalette.inkError)
            }

            if !appState.allLineups.isEmpty && !sandboxConditions.isEmpty {
                HStack {
                    Text("Apply these rules to a lineup step:")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Menu("Attach to Lineup…") {
                        ForEach(appState.allLineups) { lineup in
                            if let firstStep = lineup.steps.first {
                                let stepName = appState.dashboardMap[firstStep.pageId]?.name ?? firstStep.pageId
                                Button("\(lineup.name) → \(stepName)") {
                                    var copy = lineup
                                    copy.steps[0].conditions.append(contentsOf: sandboxConditions.map {
                                        var c = $0; c.id = UUID(); return c
                                    })
                                    appState.stageUpdate(copy, toastMessage: "Staged rules on \"\(lineup.name)\"")
                                }
                            }
                        }
                    }
                    .frame(width: 190)
                }
            }
        }
        .padding(18)
        .studioCard(cornerRadius: 16)
    }

    private var lineupsWithRulesSection: some View {
        let withRules = appState.allLineups.filter { $0.totalConditionCount > 0 }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Active Rules Across Fleet (\(withRules.count) lineup(s))")
                .font(.system(size: 14.5, weight: .semibold))

            if withRules.isEmpty && (appState.isLoadingLineups || appState.isRefreshingLineups) {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Loading lineup rules from Tesserae…")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 120)
            } else if withRules.isEmpty {
                ContentUnavailableView(
                    "No Rules Configured Yet",
                    systemImage: "checklist",
                    description: Text("Use a template above or open any lineup's Rules panel to start automating which dashboards appear when.")
                )
                .frame(height: 150)
            } else {
                ForEach(withRules) { lineup in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(lineup.name).font(.system(size: 13.5, weight: .semibold))
                            Text(lineup.advanceMode.displayName).neutralTag()
                            Spacer()
                            Button("Edit") { appState.editingLineup = lineup }.controlSize(.small)
                        }
                        ForEach(Array(lineup.steps.enumerated()), id: \.element.id) { idx, step in
                            if !step.conditions.isEmpty {
                                HStack(alignment: .top, spacing: 8) {
                                    Text("Step \(idx + 1) · \(appState.dashboardMap[step.pageId]?.name ?? step.pageId):")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    FlowLayout(spacing: 6) {
                                        ForEach(step.conditions) { cond in
                                            Text(cond.summaryLabel)
                                                .neutralTag()
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .studioCard(cornerRadius: 10)
                }
            }
        }
    }
}
