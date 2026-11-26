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

    /// Returns all changed, new and conflicted paths (`git status`).
    func status(at directory: URL) async throws -> [GitFileStatus]

    /// Returns commits reachable from HEAD, newest first (`git log`).
    ///
    /// - Parameters:
    ///   - skip: Number of commits to skip, for paging.
    ///   - limit: Maximum number of commits to return.
    func log(at directory: URL, skip: Int, limit: Int) async throws -> [GitCommitInfo]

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
