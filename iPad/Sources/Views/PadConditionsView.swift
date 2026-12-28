import SwiftUI

public struct PadConditionsView: View {
    @Environment(PadAppState.self) private var appState
    @State private var sandboxConditions: [LineupCondition] = [.sun(.isDay)]
    @State private var sandboxResult: ConditionTestResponse?
    @State private var sandboxError: String?
    @State private var isTesting = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerBanner
                templatesSection
                liveTesterCard
                lineupsWithRulesSection
            }
            .padding(18)
        }
        .refreshable {
            await appState.refreshHAEntities()
            await appState.refreshLineupsAndDashboards(keepLocalChanges: true)
        }
    }

    private var headerBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(StudioPalette.inkDaily.opacity(0.14))
                Image(systemName: "slider.horizontal.2.square.on.square")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(StudioPalette.inkDaily)
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text("Rules & Conditional Scheduling").font(.system(size: 17, weight: .bold, design: .rounded))
                Text("Gate dashboard steps with HA entities, local time windows, or sun offsets.")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            Spacer()
            if appState.isRefreshingEntities { ProgressView().controlSize(.small) }
        }
        .padding(16)
        .studioCard(cornerRadius: 16, tint: StudioPalette.inkDaily)
    }

    private var templatesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Starter Rule Templates").font(.system(size: 15, weight: .bold, design: .rounded))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                templateCard("Daytime Only", sub: "sun.is_day", icon: "sun.max.fill", color: StudioPalette.inkInterval) { sandboxConditions = [.sun(.isDay)] }
                templateCard("Evening Brief", sub: "18:00–23:00", icon: "moon.stars.fill", color: StudioPalette.inkDaily) { sandboxConditions = [.timeWindow(start: "18:00", end: "23:00")] }
                templateCard("After Sunset", sub: "offset -15m", icon: "sunset.fill", color: StudioPalette.inkPending) { sandboxConditions = [.sun(.afterSunset, offsetMinutes: -15)] }
                templateCard("Home Presence", sub: "person == home", icon: "house.fill", color: StudioPalette.inkLive) {
                    let first = appState.haEntities.first { $0.domain == "person" }?.value ?? "person.home"
                    sandboxConditions = [.haEntity(first, op: .equals, value: "home")]
                }
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 16)
    }

    private func templateCard(_ title: String, sub: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(color)
                Text(title).font(.system(size: 13.5, weight: .bold, design: .rounded))
                Text(sub).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(StudioPalette.elevatedSurface))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.28), lineWidth: 0.9))
        }
        .buttonStyle(.plain)
    }

    private var liveTesterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Live Condition Tester").font(.system(size: 15, weight: .bold, design: .rounded))
            FlowLayout(spacing: 8) {
                Button("+ Time") { sandboxConditions.append(.timeWindow()) }.buttonStyle(.bordered).controlSize(.small)
                Button("+ Sun") { sandboxConditions.append(.sun(.isDay)) }.buttonStyle(.bordered).controlSize(.small)
                Button("+ HA Entity") { sandboxConditions.append(.haEntity()) }.buttonStyle(.bordered).controlSize(.small)
                Button {
                    Task {
                        isTesting = true; sandboxError = nil; sandboxResult = nil
                        let res = await appState.testConditionsLive(sandboxConditions)
                        isTesting = false
                        switch res {
                        case .success(let r): sandboxResult = r
                        case .failure(let e): sandboxError = e.localizedDescription
                        }
                    }
                } label: {
                    if isTesting { ProgressView().controlSize(.small) }
                    else { Label("Test Live", systemImage: "bolt.fill").fontWeight(.semibold) }
                }
                .buttonStyle(.borderedProminent).tint(StudioPalette.inkDaily)
                .disabled(sandboxConditions.isEmpty || isTesting)
            }

            ForEach(Array(sandboxConditions.enumerated()), id: \.element.id) { idx, _ in
                PadConditionEditorRow(condition: $sandboxConditions[idx], haEntities: appState.haEntities) {
                    sandboxConditions.remove(at: idx)
                }
            }

            if let res = sandboxResult {
                VStack(alignment: .leading, spacing: 6) {
                    Label(res.allPassed ? "ALL PASSED" : "BLOCKED", systemImage: res.allPassed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(res.allPassed ? StudioPalette.inkLive : StudioPalette.inkError)
                    ForEach(res.results) { item in
                        HStack(spacing: 8) {
                            Text(item.passed ? "PASS" : "FAIL").inkBadge(color: item.passed ? StudioPalette.inkLive : StudioPalette.inkError, filled: true)
                            Text(item.observed).font(.system(size: 12, design: .monospaced))
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill((res.allPassed ? StudioPalette.inkLive : StudioPalette.inkError).opacity(0.08)))
            } else if let err = sandboxError {
                Text(err).font(.system(size: 12.5)).foregroundStyle(StudioPalette.inkError)
            }
        }
        .padding(16)
        .studioCard(cornerRadius: 16)
    }

    private var lineupsWithRulesSection: some View {
        let withRules = appState.allLineups.filter { $0.totalConditionCount > 0 }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Active Rules Across Fleet (\(withRules.count))").font(.system(size: 15, weight: .bold, design: .rounded))
            if withRules.isEmpty {
                ContentUnavailableView("No Rules Yet", systemImage: "checklist", description: Text("Add rules inside any lineup editor or test templates above."))
                    .frame(height: 140)
                    .studioCard(cornerRadius: 14)
            } else {
                ForEach(withRules) { lineup in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(lineup.name).font(.system(size: 14, weight: .bold, design: .rounded))
                            Text(lineup.advanceMode.displayName).inkBadge(color: StudioPalette.inkCycle)
                            Spacer()
                            Button("Edit") { appState.editingLineup = lineup }.buttonStyle(.bordered).controlSize(.small)
                        }
                        ForEach(Array(lineup.steps.enumerated()), id: \.element.id) { idx, step in
                            if !step.conditions.isEmpty {
                                FlowLayout(spacing: 6) {
                                    Text("Step \(idx + 1):").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                                    ForEach(step.conditions) { cond in Text(cond.summaryLabel).inkBadge(color: StudioPalette.inkDaily) }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .studioCard(cornerRadius: 14)
                }
            }
        }
    }
}
