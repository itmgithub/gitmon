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

    /// Number of commits loaded per page.
    static let pageSize = 50

    @State private var commits: [GitCommitInfo] = []
    @State private var hasMore = true
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            ForEach(commits) { commit in
                NavigationLink(value: Route.commit(repositoryID: session.repositoryID, commit: commit)) {
                    CommitRow(commit: commit, isHead: commit.id == session.info?.headCommit?.id)
                }
                .onAppear {
                    if commit.id == commits.last?.id { Task { await loadNextPage() } }
                }
            }
            if isLoading {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .overlay {
            if commits.isEmpty && !isLoading {
                if let errorMessage {
                    ContentUnavailableView(L10n.tr("log.error"), systemImage: "exclamationmark.triangle", description: Text(errorMessage))
                } else {
                    ContentUnavailableView(L10n.tr("header.noCommits"), systemImage: "clock")
                }
            }
        }
        .navigationTitle(L10n.tr("log.title"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await reload() }
        // Reload when HEAD moves (commit, pull) while this screen exists.
        .task(id: session.info?.headCommit?.id) { await reload() }
    }

    private func reload() async {
        commits = []
        hasMore = true
        await loadNextPage()
    }

    private func loadNextPage() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await session.history(skip: commits.count, limit: Self.pageSize)
            commits += page
            hasMore = page.count == Self.pageSize
            errorMessage = nil
        } catch {
            hasMore = false
            errorMessage = ErrorPresentation(error).message
        }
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
                    Text("HEAD")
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
