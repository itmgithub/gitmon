//
//  RepositorySession+Queries.swift
//  gitmon
//
//  Values derived from the git state, and the commit history.
//

import Foundation
import GitKit

extension RepositorySession {

    // MARK: - Derived state

    var isBusy: Bool { operation != nil }

    /// All changed paths, sorted.
    var changes: [GitFileStatus] {
        statuses.values.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    var hasUnstagedChanges: Bool { statuses.values.contains { $0.unstaged != nil } }

    func status(forPath path: String) -> GitFileStatus? { statuses[path] }

    /// `true` when any file below the directory has changes.
    func directoryContainsChanges(_ path: String) -> Bool {
        let prefix = path + "/"
        return statuses.keys.contains { $0.hasPrefix(prefix) }
    }

    /// One page of the commit history, newest first.
    func history(_ scope: GitLogScope, skip: Int, limit: Int) async throws -> [GitCommitInfo] {
        try await engine.log(at: files.rootDirectory, scope: scope, skip: skip, limit: limit)
    }

    /// Files changed by a commit.
    func changes(in commit: GitCommitInfo) async throws -> [GitCommitChange] {
        try await engine.changes(inCommit: commit.id, at: files.rootDirectory)
    }
}
