//
//  FakeGitEngine.swift
//  gitmonTests
//

import Foundation
import GitKit

/// A ``GitEngine`` without git: records what the app asks for and answers
/// with what the test prepared.
nonisolated final class FakeGitEngine: GitEngine, @unchecked Sendable {

    /// What a test can prepare and inspect.
    struct State {
        /// The operations in the order they were called, for example `push`.
        var calls: [String] = []
        /// The options of the last operation that connected to a server.
        var options: GitRemoteOptions?
        /// The URL of the last clone.
        var clonedURL: String?
        /// The author of the last commit.
        var author: GitSignature?
        /// Thrown by every operation that connects to a server.
        var failure: GitError?
        /// The host key the pretended server presents.
        var hostKey: (host: String, fingerprint: String)?
        /// Awaited before an operation that connects to a server continues.
        var waitWhileConnected: (@Sendable () async -> Void)?
        /// The URL of `origin` in the clone.
        var originURL: String?
        var statuses: [GitFileStatus] = []
        var commits: [GitCommitInfo] = []
        var branches: [GitBranch] = []
    }

    private let lock = NSLock()
    private var state = State()

    /// Reads or changes the state; safe from any thread.
    @discardableResult
    func with<T>(_ body: (inout State) throws -> T) rethrows -> T {
        try lock.withLock { try body(&state) }
    }

    var calls: [String] { with { $0.calls } }

    // MARK: - Operations that connect to a server

    /// Pretends to connect: checks the host key, then fails when asked to.
    private func connect(_ call: String, _ options: GitRemoteOptions) async throws {
        let prepared = with { state in
            state.calls.append(call)
            state.options = options
            return state
        }
        await prepared.waitWhileConnected?()
        if let key = prepared.hostKey, options.hostKeyValidator?(key.host, key.fingerprint) == false {
            throw GitError.hostKeyRejected(host: key.host, fingerprint: key.fingerprint)
        }
        if let failure = prepared.failure { throw failure }
    }

    /// Like libgit2, leaves a half-finished directory behind when it fails.
    func clone(remoteURL: String, to directory: URL, options: GitRemoteOptions) async throws {
        with { $0.clonedURL = remoteURL }
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent(".git"), withIntermediateDirectories: true
        )
        try await connect("clone", options)
        try Data("cloned".utf8).write(to: directory.appendingPathComponent("README.md"))
    }

    func fetch(at directory: URL, options: GitRemoteOptions) async throws { try await connect("fetch", options) }

    func pull(at directory: URL, author: GitSignature, options: GitRemoteOptions) async throws -> GitPullResult {
        try await connect("pull", options)
        return .upToDate
    }

    func push(at directory: URL, options: GitRemoteOptions) async throws {
        try await connect("push", options)
    }

    // MARK: - Local operations

    func repositoryInfo(at directory: URL) async throws -> GitRepositoryInfo { GitRepositoryInfo(branch: "main") }

    func remoteURL(at directory: URL) async throws -> String? { with { $0.originURL } }

    func setRemoteURL(_ url: String, at directory: URL) async throws { with { $0.originURL = url } }

    func status(at directory: URL) async throws -> [GitFileStatus] { with { $0.statuses } }

    func branches(at directory: URL) async throws -> [GitBranch] { with { $0.branches } }

    func createBranch(named name: String, at directory: URL) async throws { with { $0.calls.append("create \(name)") } }

    func switchBranch(to name: String, at directory: URL) async throws { with { $0.calls.append("switch \(name)") } }

    func log(at directory: URL, scope: GitLogScope, skip: Int, limit: Int) async throws -> [GitCommitInfo] {
        with { state in
            state.calls.append("log \(skip)")
            return Array(state.commits.dropFirst(skip).prefix(limit))
        }
    }

    func changes(inCommit commitID: String, at directory: URL) async throws -> [GitCommitChange] { [] }

    func add(paths: [String], at directory: URL) async throws { with { $0.calls.append("add \(paths.joined(separator: " "))") } }

    func addAll(at directory: URL) async throws { with { $0.calls.append("add all") } }

    func commit(message: String, author: GitSignature, at directory: URL) async throws -> GitCommitInfo {
        with { state in
            state.calls.append("commit \(message)")
            state.author = author
        }
        return .sample(1)
    }
}

nonisolated extension GitCommitInfo {
    static func sample(_ number: Int) -> GitCommitInfo {
        GitCommitInfo(
            id: String(format: "%040d", number), summary: "Commit \(number)", message: "Commit \(number)",
            authorName: "Ada", authorEmail: "ada@example.com", date: Date(timeIntervalSince1970: 0)
        )
    }
}
