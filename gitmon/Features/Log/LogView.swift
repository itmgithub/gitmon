//
//  LogView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// The commit history of the current branch (`git log`), newest first.
///
/// Commits are loaded in pages while scrolling, so long histories open fast.
struct LogView: View {
    let session: RepositorySession

    @State private var model: LogModel

    init(session: RepositorySession) {
        self.session = session
        _model = State(initialValue: LogModel(session: session))
    }

    var body: some View {
        List {
            ForEach(model.commits) { commit in
                NavigationLink(value: Route.commit(repositoryID: session.repositoryID, commit: commit)) {
                    CommitRow(commit: commit, isHead: commit.id == session.info?.headCommit?.id)
                }
                .onAppear { Task { await model.loadMore(after: commit) } }
            }
            if model.isLoading {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .overlay {
            if model.commits.isEmpty && !model.isLoading {
                if let errorMessage = model.errorMessage {
                    ContentUnavailableView(
                        L10n.tr("log.error"), systemImage: "exclamationmark.triangle", description: Text(errorMessage)
                    )
                } else {
                    ContentUnavailableView(L10n.tr("header.noCommits"), systemImage: "clock")
                }
            }
        }
        .navigationTitle(L10n.tr("log.title"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.reload() }
        .toolbar {
            // Pull to refresh needs a touch screen; on a Mac or with a
            // keyboard, the button and ⌘R do the same.
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model.reload() }
                } label: {
                    Label(L10n.tr("repository.refresh"), systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r")
            }
        }
        // Reload when HEAD moves (commit, pull) while this screen exists.
        .task(id: session.info?.headCommit?.id) { await model.reload() }
    }
}

/// One commit in the history list.
private struct CommitRow: View {
    let commit: GitCommitInfo
    let isHead: Bool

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
                Text(commit.date.localized(date: .abbreviated, time: .shortened))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    NavigationStack {
        LogView(session: PreviewData.session())
    }
}
