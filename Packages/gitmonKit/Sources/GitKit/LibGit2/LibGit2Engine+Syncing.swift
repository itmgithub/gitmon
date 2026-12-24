//
//  LibGit2Engine+Syncing.swift
//  GitKit
//
//  Fetch, pull (fetch and merge) and push.
//

import Foundation
import Clibgit2

extension LibGit2Engine {

    public func fetch(at directory: URL, options: GitRemoteOptions) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                // Branches that were deleted on the server disappear here too.
                try self.fetch(in: repository, options: options, prune: GIT_FETCH_PRUNE, message: "fetch")
            }
        }
    }

    private func fetch(
        in repository: OpaquePointer, options: GitRemoteOptions, prune: git_fetch_prune_t, message: String
    ) throws {
        let remote = try lookupRemote(in: repository)
        defer { git_remote_free(remote) }
        let url = git_remote_url(remote).map { String(cString: $0) } ?? ""
        var fetchOptions = git_fetch_options()
        try check(git_fetch_options_init(&fetchOptions, UInt32(GIT_FETCH_OPTIONS_VERSION)))
        fetchOptions.prune = prune
        let context = try RemoteCallbackContext(options: options, remoteURL: url)
        context.install(into: &fetchOptions.callbacks)
        try withExtendedLifetime(context) {
            let code = git_remote_fetch(remote, nil, &fetchOptions, message)
            if code < 0 { throw context.error(for: code) }
        }
    }

    @discardableResult
    public func pull(at directory: URL, author: GitSignature, options: GitRemoteOptions) async throws -> GitPullResult {
        try await perform {
            try self.withRepository(at: directory) { repository in
                guard git_repository_head_detached(repository) != 1 else { throw GitError.detachedHead }
                let branch = try self.currentBranchName(of: repository)

                // 1. git fetch origin
                try self.fetch(in: repository, options: options, prune: GIT_FETCH_PRUNE_UNSPECIFIED, message: "pull")

                // 2. Integrate origin/<branch>
                guard let upstream = try? make({
                    git_reference_lookup($0, repository, "refs/remotes/\(self.remoteName)/\(branch)")
                }) else {
                    return .upToDate // the branch does not exist on the remote (yet)
                }
                defer { git_reference_free(upstream) }
                return try self.integrate(upstream: upstream, branch: branch, in: repository, author: author)
            }
        }
    }

    public func push(at directory: URL, options: GitRemoteOptions) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                guard git_repository_head_detached(repository) != 1 else { throw GitError.detachedHead }
                let branch = try self.currentBranchName(of: repository)
                let remote = try self.lookupRemote(in: repository)
                defer { git_remote_free(remote) }
                let url = git_remote_url(remote).map { String(cString: $0) } ?? ""

                var pushOptions = git_push_options()
                try check(git_push_options_init(&pushOptions, UInt32(GIT_PUSH_OPTIONS_VERSION)))
                let context = try RemoteCallbackContext(options: options, remoteURL: url)
                context.install(into: &pushOptions.callbacks)
                try withExtendedLifetime(context) {
                    try withStringArray(["refs/heads/\(branch):refs/heads/\(branch)"]) { refspecs in
                        let code = git_remote_push(remote, refspecs, &pushOptions)
                        if code < 0 { throw context.error(for: code) }
                    }
                }
                if let rejected = context.rejectedReferences.first {
                    throw GitError.pushRejected(reference: rejected.reference, reason: rejected.reason)
                }
                self.setUpstreamIfMissing(branch: branch, in: repository)
            }
        }
    }

    // MARK: - Pull helpers

    /// Merges `upstream` into the current branch (fast-forward when possible).
    private func integrate(
        upstream: OpaquePointer, branch: String, in repository: OpaquePointer, author: GitSignature
    ) throws -> GitPullResult {
        let annotated = try make { git_annotated_commit_from_ref($0, repository, upstream) }
        defer { git_annotated_commit_free(annotated) }

        var analysis = git_merge_analysis_t(rawValue: 0)
        var preference = git_merge_preference_t(rawValue: 0)
        var heads: [OpaquePointer?] = [annotated]
        try check(git_merge_analysis(&analysis, &preference, repository, &heads, 1))

        func has(_ flag: git_merge_analysis_t) -> Bool { analysis.rawValue & flag.rawValue != 0 }

        if has(GIT_MERGE_ANALYSIS_UP_TO_DATE) {
            return .upToDate
        }
        guard let targetOID = git_annotated_commit_id(annotated) else { throw GitError.notARepository }
        let target = try make { git_commit_lookup($0, repository, targetOID) }
        defer { git_commit_free(target) }

        if has(GIT_MERGE_ANALYSIS_UNBORN) || has(GIT_MERGE_ANALYSIS_FASTFORWARD) {
            try fastForward(to: target, oid: targetOID, branch: branch, in: repository, unborn: has(GIT_MERGE_ANALYSIS_UNBORN))
            return .fastForwarded(commitInfo(from: target))
        }

        // Normal (three way) merge.
        var mergeOptions = git_merge_options()
        try check(git_merge_options_init(&mergeOptions, UInt32(GIT_MERGE_OPTIONS_VERSION)))
        var checkoutOptions = git_checkout_options()
        try check(git_checkout_options_init(&checkoutOptions, UInt32(GIT_CHECKOUT_OPTIONS_VERSION)))
        checkoutOptions.checkout_strategy = GIT_CHECKOUT_SAFE.rawValue | GIT_CHECKOUT_ALLOW_CONFLICTS.rawValue
        try check(git_merge(repository, &heads, 1, &mergeOptions, &checkoutOptions))

        let conflicts = try conflictedPaths(in: repository)
        guard conflicts.isEmpty else {
            // Leave the merge in progress so the user can resolve, add and commit.
            throw GitError.mergeConflicts(paths: conflicts)
        }
        let message = "Merge remote-tracking branch '\(remoteName)/\(branch)'\n"
        let merge = try createCommit(in: repository, message: message, author: author, requireChanges: false)
        return .merged(merge)
    }

    private func fastForward(
        to target: OpaquePointer, oid: UnsafePointer<git_oid>, branch: String,
        in repository: OpaquePointer, unborn: Bool
    ) throws {
        var checkoutOptions = git_checkout_options()
        try check(git_checkout_options_init(&checkoutOptions, UInt32(GIT_CHECKOUT_OPTIONS_VERSION)))
        checkoutOptions.checkout_strategy = GIT_CHECKOUT_SAFE.rawValue
        try check(git_checkout_tree(repository, target, &checkoutOptions))

        let refName = "refs/heads/\(branch)"
        let message = "pull: fast-forward"
        if unborn {
            let created = try make { git_reference_create($0, repository, refName, oid, 0, message) }
            git_reference_free(created)
            setUpstreamIfMissing(branch: branch, in: repository)
        } else {
            let reference = try make { git_reference_lookup($0, repository, refName) }
            defer { git_reference_free(reference) }
            let updated = try make { git_reference_set_target($0, reference, oid, message) }
            git_reference_free(updated)
        }
    }

    func conflictedPaths(in repository: OpaquePointer) throws -> [String] {
        let index = try make { git_repository_index($0, repository) }
        defer { git_index_free(index) }
        guard git_index_has_conflicts(index) == 1 else { return [] }

        let iterator = try make { git_index_conflict_iterator_new($0, index) }
        defer { git_index_conflict_iterator_free(iterator) }
        var paths: [String] = []
        var ancestor: UnsafePointer<git_index_entry>?
        var ours: UnsafePointer<git_index_entry>?
        var theirs: UnsafePointer<git_index_entry>?
        while git_index_conflict_next(&ancestor, &ours, &theirs, iterator) == 0 {
            if let entry = ours ?? theirs ?? ancestor, let path = entry.pointee.path {
                paths.append(String(cString: path))
            }
        }
        return paths
    }
}
