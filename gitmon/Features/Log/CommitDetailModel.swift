//
//  CommitDetailModel.swift
//  gitmon
//

import Foundation
import Observation
import GitKit

/// The files changed by one commit, shown by ``CommitDetailView``.
@Observable
final class CommitDetailModel {

    let commit: GitCommitInfo
    /// `nil` while loading.
    private(set) var changes: [GitCommitChange]?
    private(set) var errorMessage: String?

    @ObservationIgnored private let session: RepositorySession

    init(session: RepositorySession, commit: GitCommitInfo) {
        self.session = session
        self.commit = commit
    }

    // MARK: - Loading

    func load() async {
        do {
            changes = try await session.changes(in: commit)
            errorMessage = nil
        } catch {
            errorMessage = ErrorPresentation(error).message
        }
    }
}
