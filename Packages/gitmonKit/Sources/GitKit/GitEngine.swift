//
//  GitEngine.swift
//  GitKit
//

import Foundation

/// Abstraction of the git operations used by the app.
///
/// The app only depends on this protocol (dependency inversion), which keeps
/// the UI testable with a fake implementation and makes it possible to swap
/// the libgit2 based ``LibGit2Engine`` for another implementation later on.
///
/// All operations work on a working copy identified by its directory and are
/// asynchronous; implementations must not block the calling actor.
public protocol GitEngine: Sendable {
    /// Clones `remoteURL` into `directory` (`git clone`).
    func clone(remoteURL: String, to directory: URL, options: GitRemoteOptions) async throws

    /// Returns branch, HEAD commit and remote information.
    func repositoryInfo(at directory: URL) async throws -> GitRepositoryInfo

    /// Returns the URL of the `origin` remote (`git remote get-url origin`).
    func remoteURL(at directory: URL) async throws -> String?

    /// Points `origin` to `url` (`git remote set-url origin`). A password in
    /// the previous URL is removed from the reflogs as well.
    func setRemoteURL(_ url: String, at directory: URL) async throws

    /// Returns all changed, new and conflicted paths (`git status`).
    func status(at directory: URL) async throws -> [GitFileStatus]

    /// Returns the branches in the clone and those of `origin` as of the last
    /// fetch, sorted by name (`git branch --all`). Empty without commits.
    func branches(at directory: URL) async throws -> [GitBranch]

    /// Creates a branch at the current commit and switches to it
    /// (`git switch -c`). Uncommitted changes move along.
    func createBranch(named name: String, at directory: URL) async throws

    /// Switches to a branch (`git switch`). A branch that only exists on
    /// `origin` gets a local branch that follows it. Uncommitted changes move
    /// along; the switch is refused when one would be overwritten.
    func switchBranch(to name: String, at directory: URL) async throws

    /// Returns commits, newest first and always before their parents
    /// (`git log`, or `git log --all`).
    ///
    /// - Parameters:
    ///   - scope: The current branch, or all branches.
    ///   - skip: Number of commits to skip, for paging.
    ///   - limit: Maximum number of commits to return.
    func log(at directory: URL, scope: GitLogScope, skip: Int, limit: Int) async throws -> [GitCommitInfo]

    /// Returns the files changed by a commit, compared to its first parent
    /// (`git show --name-status`). Renames are detected.
    func changes(inCommit commitID: String, at directory: URL) async throws -> [GitCommitChange]

    /// Stages the given paths (`git add <paths>`); deleted files are removed
    /// from the index.
    func add(paths: [String], at directory: URL) async throws

    /// Stages all changes including new and deleted files (`git add -A`).
    func addAll(at directory: URL) async throws

    /// Commits the staged changes (`git commit -m`).
    @discardableResult
    func commit(message: String, author: GitSignature, at directory: URL) async throws -> GitCommitInfo

    /// Gets the branches and commits of `origin` without changing local
    /// branches or files (`git fetch --prune`).
    func fetch(at directory: URL, options: GitRemoteOptions) async throws

    /// Fetches `origin` and integrates the upstream branch (`git pull`).
    @discardableResult
    func pull(at directory: URL, author: GitSignature, options: GitRemoteOptions) async throws -> GitPullResult

    /// Pushes the current branch to `origin` (`git push`).
    func push(at directory: URL, options: GitRemoteOptions) async throws
}

public extension GitEngine {
    /// Returns `true` when `directory` contains a git working copy.
    func isRepository(at directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent(".git").path)
    }
}
