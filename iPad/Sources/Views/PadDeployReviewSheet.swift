import SwiftUI

public struct PadDeployReviewSheet: View {
    @Environment(PadAppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        let changes = appState.stagedChanges
        let issues = appState.validationIssues
        let blockingCount = issues.filter { $0.severity == .error }.count

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !issues.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Checks & Conflicts (\(issues.count))").font(.system(size: 14, weight: .bold, design: .rounded))
                            ForEach(issues) { issue in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: issue.severity == .error ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                                        .foregroundStyle(issue.severity == .error ? StudioPalette.inkError : StudioPalette.inkInterval)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(issue.lineupName): \(issue.title)").font(.system(size: 12.5, weight: .semibold))
                                        Text(issue.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 9).fill((issue.severity == .error ? StudioPalette.inkError : StudioPalette.inkInterval).opacity(0.08)))
                            }
                        }
                        .padding(14)
                        .studioCard(cornerRadius: 14)
                    }

                    if changes.isEmpty {
                        ContentUnavailableView("Everything Is Deployed", systemImage: "checkmark.seal.fill", description: Text("Your local workspace matches Tesserae."))
                            .frame(height: 180)
                    } else {
                        ForEach(changes) { ch in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    StagedBadgeView(kind: ch.kind)
                                    Text(ch.lineupName).font(.system(size: 14.5, weight: .bold, design: .rounded))
                                    Spacer()
                                    Button("Revert") { appState.revertLineup(id: ch.lineupId) }
                                        .buttonStyle(.bordered).controlSize(.small)
                                }
                                ForEach(ch.diffs) { diff in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(diff.field).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                        FlowLayout(spacing: 6) {
                                            Text(diff.before).font(.system(size: 12, design: .monospaced)).foregroundStyle(StudioPalette.inkError).strikethrough(ch.kind == .modified)
                                            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(.tertiary)
                                            Text(diff.after).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(StudioPalette.inkLive)
                                        }
                                    }
                                }
                            }
                            .padding(14)
                            .studioCard(cornerRadius: 14, isPending: true)
                        }
                    }
                }
                .padding(18)
            }
            .background(StudioPalette.paperBackground)
            .safeAreaInset(edge: .bottom) {
                if !changes.isEmpty {
                    VStack(spacing: 8) {
                        Divider()
                        if appState.isDeploying {
                            HStack(spacing: 8) { ProgressView(); Text(appState.deployProgressText).font(.system(size: 12.5)).foregroundStyle(.secondary) }
                        }
                        HStack(spacing: 12) {
                            Button("Discard All", role: .destructive) { appState.discardAllChanges(); dismiss() }
                                .buttonStyle(.bordered)
                                .disabled(appState.isDeploying)
                            Button {
                                Task { await appState.deployAll() }
                            } label: {
                                Label("Deploy \(changes.count)", systemImage: "paperplane.fill")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(blockingCount > 0 ? StudioPalette.inkError : StudioPalette.inkLive)
                            .disabled(appState.isDeploying)
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                    }
                    .background(.regularMaterial)
                }
            }
            .navigationTitle("Review & Deploy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}
