//
//  GitBranch.swift
//  GitKit
//

import Foundation

/// A branch in the clone, or a branch on the server as it was at the last
/// fetch (a remote-tracking branch).
public struct GitBranch: Sendable, Hashable, Identifiable {
    /// Name without the remote, for example `feature/search`.
    public var name: String
    /// `true` for a branch on the server (`origin/<name>`).
    public var isRemote: Bool
    /// `true` for the checked out branch.
    public var isCurrent: Bool
    /// The newest commit of the branch.
    public var commit: GitCommitInfo
    /// The branch on the server that a local branch follows, for example
    /// `origin/main`. Nil when it was never pushed.
    public var upstream: String?
    /// Commits that are not on the upstream branch.
    public var ahead: Int
    /// Commits on the upstream branch that are not on this branch.
    public var behind: Int

    public init(
        name: String, isRemote: Bool = false, isCurrent: Bool = false, commit: GitCommitInfo,
        upstream: String? = nil, ahead: Int = 0, behind: Int = 0
    ) {
        self.name = name
        self.isRemote = isRemote
        self.isCurrent = isCurrent
        self.commit = commit
        self.upstream = upstream
        self.ahead = ahead
        self.behind = behind
    }

    /// The name as git shows it: `main`, or `origin/main` on the server.
    public var displayName: String { isRemote ? "origin/\(name)" : name }

    public var id: String { displayName }

    /// `true` when this clone may be the only place that has the branch or
    /// its newest commits.
    public var isUnpushed: Bool { !isRemote && (upstream == nil || ahead > 0) }
}

/// Which commits the history contains.
public enum GitLogScope: Sendable, Hashable, CaseIterable {
    /// The checked out branch.
    case currentBranch
    /// All local branches and all branches of `origin`.
    case allBranches
}
