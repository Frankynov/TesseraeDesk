import SwiftUI
import TesseraeCore

public struct DeployReviewSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        let changes = appState.stagedChanges
        let issues = appState.validationIssues
        let blockingCount = issues.filter { $0.severity == .error }.count

        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Review & Deploy")
                        .font(.system(size: 17, weight: .semibold))
                    Text("\(changes.count) staged change(s) ready to publish to Tesserae.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
            }
            .padding(18)
            .background(StudioPalette.cardSurface)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !issues.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Checks & Conflicts (\(issues.count))")
                                .font(.system(size: 13, weight: .semibold))
                            ForEach(issues) { issue in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: issue.severity == .error ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                                        .foregroundStyle(issue.severity == .error ? StudioPalette.inkError : StudioPalette.inkInterval)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(issue.lineupName): \(issue.title)")
                                            .font(.system(size: 12, weight: .semibold))
                                        Text(issue.detail)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 8).fill((issue.severity == .error ? StudioPalette.inkError : StudioPalette.inkInterval).opacity(0.08)))
                            }
                        }
                        .padding(14)
                        .studioCard(cornerRadius: 14)
                    }

                    if changes.isEmpty {
                        ContentUnavailableView(
                            "Everything Is Deployed",
                            systemImage: "checkmark.seal.fill",
                            description: Text("Your local workspace matches Tesserae.")
                        )
                        .frame(height: 180)
                    } else {
                        ForEach(changes) { ch in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    StagedBadgeView(kind: ch.kind)
                                    Text(ch.lineupName)
                                        .font(.system(size: 13.5, weight: .semibold))
                                    Spacer()
                                    if !ch.deviceIds.isEmpty {
                                        Text(ch.deviceIds.map { appState.displayNamesMap[$0] ?? $0 }.joined(separator: ", "))
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Button("Revert") {
                                        appState.revertLineup(id: ch.lineupId)
                                    }
                                    .controlSize(.mini)
                                }

                                ForEach(ch.diffs) { diff in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(diff.field)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 96, alignment: .leading)
                                        Text(diff.before)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(StudioPalette.inkError)
                                            .strikethrough(ch.kind == .modified)
                                        Image(systemName: "arrow.right")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.tertiary)
                                        Text(diff.after)
                                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                                            .foregroundStyle(StudioPalette.inkLive)
                                        Spacer()
                                    }
                                }
                            }
                            .padding(14)
                            .studioCard(cornerRadius: 12, isPending: true)
                        }
                    }
                }
                .padding(18)
            }

            Divider()

            HStack {
                if appState.isDeploying {
                    ProgressView().controlSize(.small)
                    Text(appState.deployProgressText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else if blockingCount > 0 {
                    Label("\(blockingCount) blocking conflict(s) — fix or deploy at your own risk", systemImage: "exclamationmark.octagon")
                        .font(.system(size: 11.5))
                        .foregroundStyle(StudioPalette.inkError)
                }
                Spacer()
                if !changes.isEmpty {
                    Button("Discard All") {
                        appState.discardAllChanges()
                        dismiss()
                    }
                    .disabled(appState.isDeploying)

                    Button {
                        Task { await appState.deployAll() }
                    } label: {
                        Label("Deploy \(changes.count) Change(s)", systemImage: "paperplane.fill")
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(blockingCount > 0 ? StudioPalette.inkError : Color.accentColor)
                    .disabled(appState.isDeploying)
                }
            }
            .padding(16)
            .background(StudioPalette.cardSurface)
        }
        .background(StudioPalette.paperBackground)
    }
}
