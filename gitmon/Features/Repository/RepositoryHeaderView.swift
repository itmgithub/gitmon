//
//  RepositoryHeaderView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// Information shown above the file tree: branch, last commit (id, message,
/// author, date and time), remote and synchronisation state.
struct RepositoryHeaderView: View {
    let session: RepositorySession
    @Environment(Router.self) private var router

    var body: some View {
        if let info = session.info {
            VStack(alignment: .leading, spacing: 10) {
                if info.isMerging {
                    Label(L10n.tr("header.merging"), systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow {
                        Label(L10n.tr("header.branch"), systemImage: "arrow.triangle.branch")
                            .foregroundStyle(.secondary)
                        Button(info.branch ?? L10n.tr("header.detached")) {
                            router.push(.branches(repositoryID: session.repositoryID))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityHint(L10n.tr("branches.title"))
                    }
                    if let commit = info.headCommit {
                        row(L10n.tr("header.commit"), value: commit.shortID, systemImage: "number", monospaced: true)
                        row(L10n.tr("header.message"), value: commit.summary, systemImage: "text.bubble")
                        row(L10n.tr("header.author"), value: commit.authorName, systemImage: "person")
                        row(
                            L10n.tr("header.date"),
                            value: commit.date.localized(date: .abbreviated, time: .standard),
                            systemImage: "calendar"
                        )
                    } else {
                        row(L10n.tr("header.commit"), value: L10n.tr("header.noCommits"), systemImage: "number")
                    }
                    if let remote = info.remoteURL {
                        row(L10n.tr("header.remote"), value: remote, systemImage: "network")
                    }
                    row(L10n.tr("header.sync"), value: syncDescription(info), systemImage: "arrow.up.arrow.down")
                    row(
                        L10n.tr("header.changes"),
                        value: session.statuses.isEmpty ? L10n.tr("header.clean") : L10n.tr("header.changeCount", session.statuses.count),
                        systemImage: "pencil.and.list.clipboard"
                    )
                }
                .font(.footnote)
            }
            .padding(.vertical, 4)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }

    private func row(_ title: String, value: String, systemImage: String, monospaced: Bool = false) -> some View {
        GridRow {
            Label(title, systemImage: systemImage)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
            Text(value)
                .monospaced(monospaced)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    private func syncDescription(_ info: GitRepositoryInfo) -> String {
        guard let upstream = info.upstreamBranch else { return L10n.tr("header.noUpstream") }
        if info.ahead == 0 && info.behind == 0 { return L10n.tr("header.inSync", upstream) }
        return L10n.tr("header.aheadBehind", info.ahead, info.behind, upstream)
    }
}

#Preview {
    let dependencies = PreviewData.dependencies()
    RepositoryHeaderView(session: PreviewData.session(in: dependencies))
        .padding()
        .previewEnvironment(dependencies)
}
