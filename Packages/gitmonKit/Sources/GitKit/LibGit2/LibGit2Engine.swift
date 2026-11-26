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

    private let queue = DispatchQueue(label: "nl.itmon.gitmon.LibGit2Engine", qos: .userInitiated)

    /// Name of the remote all network operations use.
    private let remoteName = "origin"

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

            let context = RemoteCallbackContext(options: options)
            context.install(into: &cloneOptions.fetch_opts.callbacks)
            try withExtendedLifetime(context) {
                var repository: OpaquePointer?
                let code = git_clone(&repository, remoteURL, directory.path, &cloneOptions)
                git_repository_free(repository)
                if code < 0 { throw context.error(for: code) }
            }
        }
    }

    public func repositoryInfo(at directory: URL) async throws -> GitRepositoryInfo {
        try await perform {
            try self.withRepository(at: directory) { repository in
                var info = GitRepositoryInfo()
                info.isEmpty = git_repository_is_empty(repository) == 1
                info.isHeadDetached = git_repository_head_detached(repository) == 1
                info.isMerging = git_repository_state(repository) == GIT_REPOSITORY_STATE_MERGE.rawValue
                info.remoteURL = self.remoteURL(of: repository)

                guard let head = try? make({ git_repository_head($0, repository) }) else {
                    // Unborn branch (no commits yet): take the name from HEAD.
                    info.branch = self.unbornBranchName(of: repository)
                    return info
                }
                defer { git_reference_free(head) }

                if !info.isHeadDetached {
                    info.branch = git_reference_shorthand(head).map { String(cString: $0) }
                }
                if let commit = try? self.peelToCommit(head) {
                    info.headCommit = commitInfo(from: commit)
                    git_commit_free(commit)
                }
                if let upstream = try? make({ git_branch_upstream($0, head) }) {
                    defer { git_reference_free(upstream) }
                    info.upstreamBranch = git_reference_shorthand(upstream).map { String(cString: $0) }
                    if let local = git_reference_target(head), let remote = git_reference_target(upstream) {
                        var ahead = 0, behind = 0
                        if git_graph_ahead_behind(&ahead, &behind, repository, local, remote) == 0 {
                            info.ahead = ahead
                            info.behind = behind
                        }
                    }
                }
                return info
            }
        }
    }

    public func status(at directory: URL) async throws -> [GitFileStatus] {
        try await perform {
            try self.withRepository(at: directory) { repository in
                var options = git_status_options()
                try check(git_status_options_init(&options, UInt32(GIT_STATUS_OPTIONS_VERSION)))
                options.show = GIT_STATUS_SHOW_INDEX_AND_WORKDIR
                options.flags = GIT_STATUS_OPT_INCLUDE_UNTRACKED.rawValue
                    | GIT_STATUS_OPT_RECURSE_UNTRACKED_DIRS.rawValue
                    | GIT_STATUS_OPT_SORT_CASE_INSENSITIVELY.rawValue

                let list = try make { git_status_list_new($0, repository, &options) }
                defer { git_status_list_free(list) }

                var result: [GitFileStatus] = []
                for index in 0..<git_status_list_entrycount(list) {
                    guard let entry = git_status_byindex(list, index)?.pointee else { continue }
                    let delta = entry.index_to_workdir ?? entry.head_to_index
                    guard let pathPointer = delta?.pointee.new_file.path ?? delta?.pointee.old_file.path else { continue }
                    let flags = entry.status.rawValue
                    result.append(GitFileStatus(
                        path: String(cString: pathPointer),
                        staged: Self.stagedChange(flags),
                        unstaged: Self.unstagedChange(flags)
                    ))
                }
                return result
            }
        }
    }

    public func log(at directory: URL, skip: Int, limit: Int) async throws -> [GitCommitInfo] {
        try await perform {
            try self.withRepository(at: directory) { repository in
                // An unborn branch has no history (and revwalk would fail).
                guard git_repository_is_empty(repository) != 1, limit > 0 else { return [] }

                let walker = try make { git_revwalk_new($0, repository) }
                defer { git_revwalk_free(walker) }
                try check(git_revwalk_sorting(walker, GIT_SORT_TOPOLOGICAL.rawValue | GIT_SORT_TIME.rawValue))
                try check(git_revwalk_push_head(walker))

                var commits: [GitCommitInfo] = []
                var oid = git_oid()
                var index = 0
                while commits.count < limit, git_revwalk_next(&oid, walker) == 0 {
                    defer { index += 1 }
                    guard index >= skip else { continue }
                    let commit = try make { git_commit_lookup($0, repository, &oid) }
                    defer { git_commit_free(commit) }
                    commits.append(commitInfo(from: commit))
                }
                return commits
            }
        }
    }

    public func changes(inCommit commitID: String, at directory: URL) async throws -> [GitCommitChange] {
        try await perform {
            try self.withRepository(at: directory) { repository in
                var oid = git_oid()
                try check(git_oid_fromstr(&oid, commitID))
                let commit = try make { git_commit_lookup($0, repository, &oid) }
                defer { git_commit_free(commit) }
                let tree = try make { git_commit_tree($0, commit) }
                defer { git_tree_free(tree) }

                // The root commit is compared with an empty tree (nil).
                var parentTree: OpaquePointer?
                if git_commit_parentcount(commit) > 0 {
                    let parent = try make { git_commit_parent($0, commit, 0) }
                    defer { git_commit_free(parent) }
                    parentTree = try make { git_commit_tree($0, parent) }
                }
                defer { git_tree_free(parentTree) }

                var options = git_diff_options()
                try check(git_diff_options_init(&options, UInt32(GIT_DIFF_OPTIONS_VERSION)))
                let diff = try make { git_diff_tree_to_tree($0, repository, parentTree, tree, &options) }
                defer { git_diff_free(diff) }
                try check(git_diff_find_similar(diff, nil))

                return (0..<git_diff_num_deltas(diff)).compactMap { index -> GitCommitChange? in
                    guard let delta = git_diff_get_delta(diff, index)?.pointee,
                          let change = Self.change(for: delta.status) else { return nil }
                    let newPath = delta.new_file.path.map { String(cString: $0) }
                    let oldPath = delta.old_file.path.map { String(cString: $0) }
                    return GitCommitChange(
                        path: newPath ?? oldPath ?? "",
                        oldPath: change == .renamed ? oldPath : nil,
                        change: change
                    )
                }
            }
        }
    }

    public func add(paths: [String], at directory: URL) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                let index = try make { git_repository_index($0, repository) }
                defer { git_index_free(index) }
                for path in paths {
                    let exists = FileManager.default.fileExists(atPath: directory.appendingPathComponent(path).path)
                    // A deleted file is staged by removing it from the index.
                    try check(exists ? git_index_add_bypath(index, path) : git_index_remove_bypath(index, path))
                }
                try check(git_index_write(index))
            }
        }
    }

    public func addAll(at directory: URL) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                let index = try make { git_repository_index($0, repository) }
                defer { git_index_free(index) }
                try withStringArray(["*"]) { pathspec in
                    // add_all picks up new and modified files, update_all deletions.
                    try check(git_index_add_all(index, pathspec, GIT_INDEX_ADD_DEFAULT.rawValue, nil, nil))
                    try check(git_index_update_all(index, pathspec, nil, nil))
                }
                try check(git_index_write(index))
            }
        }
    }

    @discardableResult
    public func commit(message: String, author: GitSignature, at directory: URL) async throws -> GitCommitInfo {
        try await perform {
            try self.withRepository(at: directory) { repository in
                try self.createCommit(in: repository, message: message, author: author, requireChanges: true)
            }
        }
    }

    @discardableResult
    public func pull(at directory: URL, author: GitSignature, options: GitRemoteOptions) async throws -> GitPullResult {
        try await perform {
            try self.withRepository(at: directory) { repository in
                guard git_repository_head_detached(repository) != 1 else { throw GitError.detachedHead }
                let branch = try self.currentBranchName(of: repository)
                let remote = try self.lookupRemote(in: repository)
                defer { git_remote_free(remote) }

                // 1. git fetch origin
                var fetchOptions = git_fetch_options()
                try check(git_fetch_options_init(&fetchOptions, UInt32(GIT_FETCH_OPTIONS_VERSION)))
                let context = RemoteCallbackContext(options: options)
                context.install(into: &fetchOptions.callbacks)
                try withExtendedLifetime(context) {
                    let code = git_remote_fetch(remote, nil, &fetchOptions, "pull")
                    if code < 0 { throw context.error(for: code) }
                }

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

                var pushOptions = git_push_options()
                try check(git_push_options_init(&pushOptions, UInt32(GIT_PUSH_OPTIONS_VERSION)))
                let context = RemoteCallbackContext(options: options)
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

    private func conflictedPaths(in repository: OpaquePointer) throws -> [String] {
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

    // MARK: - Commit helper

    /// Writes the index as a tree and commits it on HEAD. When a merge is in
    /// progress, the merge heads become additional parents and the merge state
    /// is cleaned up afterwards.
    private func createCommit(
        in repository: OpaquePointer, message: String, author: GitSignature, requireChanges: Bool
    ) throws -> GitCommitInfo {
        let index = try make { git_repository_index($0, repository) }
        defer { git_index_free(index) }
        if git_index_has_conflicts(index) == 1 {
            throw GitError.mergeConflicts(paths: try conflictedPaths(in: repository))
        }

        var treeOID = git_oid()
        try check(git_index_write_tree(&treeOID, index))
        let tree = try make { git_tree_lookup($0, repository, &treeOID) }
        defer { git_tree_free(tree) }

        // Parents: HEAD (unless the branch is unborn) plus merge heads.
        var parents: [OpaquePointer?] = []
        defer { parents.forEach { git_commit_free($0) } }
        var headOID = git_oid()
        if git_reference_name_to_id(&headOID, repository, "HEAD") == 0 {
            parents.append(try make { git_commit_lookup($0, repository, &headOID) })
        }
        let isMerging = git_repository_state(repository) == GIT_REPOSITORY_STATE_MERGE.rawValue
        if isMerging {
            for oid in try mergeHeads(of: repository) {
                var oid = oid
                parents.append(try make { git_commit_lookup($0, repository, &oid) })
            }
        }

        if requireChanges && !isMerging {
            if let head = parents.first, let head, let headTree = git_commit_tree_id(head),
               git_oid_equal(headTree, &treeOID) == 1 {
                throw GitError.nothingToCommit
            }
            if parents.isEmpty && git_index_entrycount(index) == 0 {
                throw GitError.nothingToCommit
            }
        }

        var signature: UnsafeMutablePointer<git_signature>?
        try check(git_signature_now(&signature, author.name, author.email))
        defer { git_signature_free(signature) }

        var text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        text.append("\n")

        var commitOID = git_oid()
        try check(git_commit_create(
            &commitOID, repository, "HEAD", signature, signature, "UTF-8", text, tree, parents.count, &parents
        ))
        if isMerging {
            git_repository_state_cleanup(repository)
        }
        let commit = try make { git_commit_lookup($0, repository, &commitOID) }
        defer { git_commit_free(commit) }
        return commitInfo(from: commit)
    }

    private func mergeHeads(of repository: OpaquePointer) throws -> [git_oid] {
        final class Collector { var oids: [git_oid] = [] }
        let collector = Collector()
        let unmanaged = Unmanaged.passRetained(collector)
        defer { unmanaged.release() }
        try check(git_repository_mergehead_foreach(repository, { oid, payload in
            guard let oid, let payload else { return 0 }
            Unmanaged<Collector>.fromOpaque(payload).takeUnretainedValue().oids.append(oid.pointee)
            return 0
        }, unmanaged.toOpaque()))
        return collector.oids
    }

    // MARK: - Repository helpers

    /// Runs `operation` on the engine queue and awaits its result.
    private func perform<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try operation() })
            }
        }
    }

    /// Opens the repository at `directory` for the duration of `body`.
    private func withRepository<T>(at directory: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        guard isRepository(at: directory) else { throw GitError.notARepository }
        let repository = try make { git_repository_open($0, directory.path) }
        defer { git_repository_free(repository) }
        return try body(repository)
    }

    private func peelToCommit(_ reference: OpaquePointer) throws -> OpaquePointer {
        try make { git_reference_peel($0, reference, GIT_OBJECT_COMMIT) }
    }

    private func lookupRemote(in repository: OpaquePointer) throws -> OpaquePointer {
        guard let remote = try? make({ git_remote_lookup($0, repository, remoteName) }) else {
            throw GitError.noRemote
        }
        return remote
    }

    private func remoteURL(of repository: OpaquePointer) -> String? {
        guard let remote = try? make({ git_remote_lookup($0, repository, remoteName) }) else { return nil }
        defer { git_remote_free(remote) }
        return git_remote_url(remote).map { String(cString: $0) }
    }

    /// Name of the checked out branch, also when it has no commits yet.
    private func currentBranchName(of repository: OpaquePointer) throws -> String {
        if let head = try? make({ git_repository_head($0, repository) }) {
            defer { git_reference_free(head) }
            if let name = git_reference_shorthand(head) { return String(cString: name) }
        }
        if let name = unbornBranchName(of: repository) { return name }
        throw GitError.detachedHead
    }

    /// Reads the branch HEAD symbolically points to (`refs/heads/main` → `main`).
    private func unbornBranchName(of repository: OpaquePointer) -> String? {
        guard let head = try? make({ git_reference_lookup($0, repository, "HEAD") }) else { return nil }
        defer { git_reference_free(head) }
        guard let target = git_reference_symbolic_target(head) else { return nil }
        let name = String(cString: target)
        let prefix = "refs/heads/"
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }

    /// Configures `origin/<branch>` as upstream when no upstream is set yet,
    /// so that ahead/behind information becomes available.
    private func setUpstreamIfMissing(branch: String, in repository: OpaquePointer) {
        guard let local = try? make({ git_branch_lookup($0, repository, branch, GIT_BRANCH_LOCAL) }) else { return }
        defer { git_reference_free(local) }
        if let upstream = try? make({ git_branch_upstream($0, local) }) {
            git_reference_free(upstream)
            return
        }
        git_branch_set_upstream(local, "\(remoteName)/\(branch)")
    }

    // MARK: - Status flag mapping

    private static func change(for delta: git_delta_t) -> GitChange? {
        switch delta {
        case GIT_DELTA_ADDED, GIT_DELTA_COPIED: .added
        case GIT_DELTA_DELETED: .deleted
        case GIT_DELTA_MODIFIED: .modified
        case GIT_DELTA_RENAMED: .renamed
        case GIT_DELTA_TYPECHANGE: .typeChanged
        default: nil
        }
    }

    private static func stagedChange(_ flags: UInt32) -> GitChange? {
        if flags & GIT_STATUS_CONFLICTED.rawValue != 0 { return .conflicted }
        if flags & GIT_STATUS_INDEX_NEW.rawValue != 0 { return .added }
        if flags & GIT_STATUS_INDEX_MODIFIED.rawValue != 0 { return .modified }
        if flags & GIT_STATUS_INDEX_DELETED.rawValue != 0 { return .deleted }
        if flags & GIT_STATUS_INDEX_RENAMED.rawValue != 0 { return .renamed }
        if flags & GIT_STATUS_INDEX_TYPECHANGE.rawValue != 0 { return .typeChanged }
        return nil
    }

    private static func unstagedChange(_ flags: UInt32) -> GitChange? {
        if flags & GIT_STATUS_CONFLICTED.rawValue != 0 { return .conflicted }
        if flags & GIT_STATUS_WT_NEW.rawValue != 0 { return .untracked }
        if flags & GIT_STATUS_WT_MODIFIED.rawValue != 0 { return .modified }
        if flags & GIT_STATUS_WT_DELETED.rawValue != 0 { return .deleted }
        if flags & GIT_STATUS_WT_RENAMED.rawValue != 0 { return .renamed }
        if flags & GIT_STATUS_WT_TYPECHANGE.rawValue != 0 { return .typeChanged }
        return nil
    }
}
