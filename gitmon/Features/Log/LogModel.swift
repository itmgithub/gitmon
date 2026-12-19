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

    private(set) var commits: [GitCommitInfo] = []
    private(set) var hasMore = true
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let session: RepositorySession

    init(session: RepositorySession) {
        self.session = session
    }

    // MARK: - Loading

    /// Starts again from the newest commit.
    func reload() async {
        commits = []
        hasMore = true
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
