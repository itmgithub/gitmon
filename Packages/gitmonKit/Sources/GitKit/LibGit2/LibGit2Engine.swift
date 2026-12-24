//
//  LibGit2Engine.swift
//  GitKit
//

import Foundation
import Clibgit2

/// ``GitEngine`` implementation backed by libgit2.
///
/// libgit2 calls are blocking, so every operation runs on a private serial
/// dispatch queue. Serial execution also guarantees that two operations never
/// touch the same repository concurrently.
public final class LibGit2Engine: GitEngine {

    private let queue = DispatchQueue(label: "nl.notmi.gitmon.LibGit2Engine", qos: .userInitiated)

    /// Name of the remote all network operations use.
    let remoteName = "origin"

    public init() {
        LibGit2Runtime.ensureInitialized()
    }

    /// Version of the bundled libgit2, for example `1.9.7`.
    public static var libraryVersion: String {
        var major: Int32 = 0, minor: Int32 = 0, revision: Int32 = 0
        git_libgit2_version(&major, &minor, &revision)
        return "\(major).\(minor).\(revision)"
    }

    // MARK: - GitEngine

    public func clone(remoteURL: String, to directory: URL, options: GitRemoteOptions) async throws {
        try await perform {
            var cloneOptions = git_clone_options()
            try check(git_clone_options_init(&cloneOptions, UInt32(GIT_CLONE_OPTIONS_VERSION)))
            cloneOptions.checkout_opts.checkout_strategy = GIT_CHECKOUT_SAFE.rawValue

            let context = try RemoteCallbackContext(options: options, remoteURL: remoteURL)
            context.install(into: &cloneOptions.fetch_opts.callbacks)
            try withExtendedLifetime(context) {
                var repository: OpaquePointer?
                let code = git_clone(&repository, remoteURL, directory.path, &cloneOptions)
                git_repository_free(repository)
                if code < 0 { throw context.error(for: code) }
            }
        }
    }

    // MARK: - Repository helpers

    /// Runs `operation` on the engine queue and awaits its result.
    func perform<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try operation() })
            }
        }
    }

    /// Opens the repository at `directory` for the duration of `body`.
    func withRepository<T>(at directory: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        guard isRepository(at: directory) else { throw GitError.notARepository }
        let repository = try make { git_repository_open($0, directory.path) }
        defer { git_repository_free(repository) }
        return try body(repository)
    }

    func peelToCommit(_ reference: OpaquePointer) throws -> OpaquePointer {
        try make { git_reference_peel($0, reference, GIT_OBJECT_COMMIT) }
    }

    func lookupRemote(in repository: OpaquePointer) throws -> OpaquePointer {
        guard let remote = try? make({ git_remote_lookup($0, repository, remoteName) }) else {
            throw GitError.noRemote
        }
        return remote
    }

    func remoteURL(of repository: OpaquePointer) -> String? {
        guard let remote = try? make({ git_remote_lookup($0, repository, remoteName) }) else { return nil }
        defer { git_remote_free(remote) }
        return git_remote_url(remote).map { String(cString: $0) }
    }

    /// Name of the checked out branch, also when it has no commits yet.
    func currentBranchName(of repository: OpaquePointer) throws -> String {
        if let head = try? make({ git_repository_head($0, repository) }) {
            defer { git_reference_free(head) }
            if let name = git_reference_shorthand(head) { return String(cString: name) }
        }
        if let name = unbornBranchName(of: repository) { return name }
        throw GitError.detachedHead
    }

    /// Reads the branch HEAD symbolically points to (`refs/heads/main` → `main`).
    func unbornBranchName(of repository: OpaquePointer) -> String? {
        guard let head = try? make({ git_reference_lookup($0, repository, "HEAD") }) else { return nil }
        defer { git_reference_free(head) }
        guard let target = git_reference_symbolic_target(head) else { return nil }
        let name = String(cString: target)
        let prefix = "refs/heads/"
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }

    /// Configures `origin/<branch>` as upstream when no upstream is set yet,
    /// so that ahead/behind information becomes available.
    func setUpstreamIfMissing(branch: String, in repository: OpaquePointer) {
        guard let local = try? make({ git_branch_lookup($0, repository, branch, GIT_BRANCH_LOCAL) }) else { return }
        defer { git_reference_free(local) }
        if let upstream = try? make({ git_branch_upstream($0, local) }) {
            git_reference_free(upstream)
            return
        }
        git_branch_set_upstream(local, "\(remoteName)/\(branch)")
    }
}
