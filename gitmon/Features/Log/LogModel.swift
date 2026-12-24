//
//  LogModel.swift
//  gitmon
//

import Foundation
import Observation
import GitKit

/// The commit history shown by ``LogView``, loaded in pages so long
/// histories open fast.
@Observable
final class LogModel {

    /// Number of commits loaded per page.
    static let pageSize = 50

    /// Changing it needs a ``reload()``.
    var scope: GitLogScope = .currentBranch
    private(set) var commits: [GitCommitInfo] = []
    /// The branch diagram: a row for each of ``commits``, by commit id.
    private(set) var graphRows: [String: CommitGraph.Row] = [:]
    /// The number of lanes the diagram needs.
    private(set) var graphWidth = 0
    private(set) var hasMore = true
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let session: RepositorySession
    @ObservationIgnored private var graph = CommitGraph()
    /// Counts reloads, so a page that was requested before one is ignored.
    @ObservationIgnored private var generation = 0

    init(session: RepositorySession) {
        self.session = session
    }

    // MARK: - Loading

    /// Starts again from the newest commit.
    func reload() async {
        generation += 1
        commits = []
        graph = CommitGraph()
        graphRows = [:]
        graphWidth = 0
        hasMore = true
        isLoading = false
        await loadNextPage()
    }

    /// Loads the next page when `commit` is the last one loaded, so the list
    /// grows while the user scrolls.
    func loadMore(after commit: GitCommitInfo) async {
        guard commit.id == commits.last?.id else { return }
        await loadNextPage()
    }

    // MARK: - Private

    private func loadNextPage() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        let generation = generation
        defer { if generation == self.generation { isLoading = false } }
        do {
            let page = try await session.history(scope, skip: commits.count, limit: Self.pageSize)
            guard generation == self.generation else { return }
            commits += page
            for commit in page {
                let row = graph.add(commit)
                graphRows[commit.id] = row
                graphWidth = max(graphWidth, row.width)
            }
            hasMore = page.count == Self.pageSize
            errorMessage = nil
        } catch {
            guard generation == self.generation else { return }
            hasMore = false
            errorMessage = ErrorPresentation(error).message
        }
    }
}
