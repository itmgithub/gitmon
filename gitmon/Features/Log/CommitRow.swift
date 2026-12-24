//
//  CommitRow.swift
//  gitmon
//

import SwiftUI
import GitKit

/// One commit in the history list.
struct CommitRow: View {
    let commit: GitCommitInfo
    let isHead: Bool
    /// Branches of which this is the newest commit.
    var branches: [GitBranch] = []
    /// Leaves out the time, for when the branch diagram takes up space.
    var isCompact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if commit.isMerge {
                    Image(systemName: "arrow.triangle.merge")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(L10n.tr("log.merge"))
                }
                Text(commit.summary)
                    .font(.callout)
                    .lineLimit(2)
            }
            ForEach(branches) { branch in
                HStack(spacing: 4) {
                    Image(systemName: branch.isRemote ? "cloud" : "arrow.triangle.branch")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text(branch.displayName)
                }
                .font(.caption2.weight(branch.isCurrent ? .bold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.tint.opacity(0.15), in: Capsule())
            }
            HStack(spacing: 8) {
                Text(commit.shortID)
                    .monospaced()
                    .foregroundStyle(.tint)
                if isHead {
                    Text(verbatim: "HEAD")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.tint.opacity(0.15), in: Capsule())
                }
                Text(commit.authorName)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(commit.date.localized(date: .abbreviated, time: isCompact ? .omitted : .shortened))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
