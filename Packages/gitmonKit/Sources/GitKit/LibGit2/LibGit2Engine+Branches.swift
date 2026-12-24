//
//  LibGit2Engine+Branches.swift
//  GitKit
//
//  Listing, creating and switching branches.
//

import Foundation
import Clibgit2

extension LibGit2Engine {

    public func branches(at directory: URL) async throws -> [GitBranch] {
        try await perform {
            try self.withRepository(at: directory) { repository in
                let iterator = try make { git_branch_iterator_new($0, repository, GIT_BRANCH_ALL) }
                defer { git_branch_iterator_free(iterator) }
                var result: [GitBranch] = []
                var reference: OpaquePointer?
                var type = GIT_BRANCH_LOCAL
                while git_branch_next(&reference, &type, iterator) == 0, let current = reference {
                    defer { git_reference_free(current) }
                    if let branch = self.branch(from: current, isRemote: type == GIT_BRANCH_REMOTE, in: repository) {
                        result.append(branch)
                    }
                }
                return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
        }
    }

    public func createBranch(named name: String, at directory: URL) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                try self.refuseDuringMerge(repository)
                var isValid: Int32 = 0
                guard git_branch_name_is_valid(&isValid, name) == 0, isValid == 1 else {
                    throw GitError.invalidBranchName(name)
                }
                for (candidate, type) in [(name, GIT_BRANCH_LOCAL), ("\(self.remoteName)/\(name)", GIT_BRANCH_REMOTE)] {
                    if let existing = try? make({ git_branch_lookup($0, repository, candidate, type) }) {
                        git_reference_free(existing)
                        throw GitError.branchExists(name)
                    }
                }
                // Without commits there is nothing to point the branch to:
                // only the name of the branch that will be born changes.
                if let head = try? make({ git_repository_head($0, repository) }) {
                    defer { git_reference_free(head) }
                    let commit = try self.peelToCommit(head)
                    defer { git_commit_free(commit) }
                    git_reference_free(try make { git_branch_create($0, repository, name, commit, 0) })
                }
                // The same commit, so the files stay as they are.
                try check(git_repository_set_head(repository, "refs/heads/\(name)"))
            }
        }
    }

    public func switchBranch(to name: String, at directory: URL) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                try self.refuseDuringMerge(repository)
                if let local = try? make({ git_branch_lookup($0, repository, name, GIT_BRANCH_LOCAL) }) {
                    defer { git_reference_free(local) }
                    let commit = try self.peelToCommit(local)
                    defer { git_commit_free(commit) }
                    try self.checkOut(commit, in: repository)
                } else {
                    // First time: make a local branch that follows the server.
                    let upstream = "\(self.remoteName)/\(name)"
                    let remote = try make { git_branch_lookup($0, repository, upstream, GIT_BRANCH_REMOTE) }
                    defer { git_reference_free(remote) }
                    let commit = try self.peelToCommit(remote)
                    defer { git_commit_free(commit) }
                    // The files first: when that fails, no branch is left behind.
                    try self.checkOut(commit, in: repository)
                    let local = try make { git_branch_create($0, repository, name, commit, 0) }
                    defer { git_reference_free(local) }
                    try check(git_branch_set_upstream(local, upstream))
                }
                try check(git_repository_set_head(repository, "refs/heads/\(name)"))
            }
        }
    }

    // MARK: - Helpers

    /// Nil for `origin/HEAD` (only a pointer) and for other remotes.
    private func branch(from reference: OpaquePointer, isRemote: Bool, in repository: OpaquePointer) -> GitBranch? {
        guard git_reference_type(reference) == GIT_REFERENCE_DIRECT,
              var name = git_reference_shorthand(reference).map({ String(cString: $0) }),
              let commit = try? peelToCommit(reference) else { return nil }
        defer { git_commit_free(commit) }
        if isRemote {
            guard name.hasPrefix("\(remoteName)/") else { return nil }
            name = String(name.dropFirst(remoteName.count + 1))
        }
        var branch = GitBranch(name: name, isRemote: isRemote, commit: commitInfo(from: commit))
        guard !isRemote else { return branch }
        branch.isCurrent = git_branch_is_head(reference) == 1
        if let upstream = try? make({ git_branch_upstream($0, reference) }) {
            defer { git_reference_free(upstream) }
            branch.upstream = git_reference_shorthand(upstream).map { String(cString: $0) }
            if let local = git_reference_target(reference), let remote = git_reference_target(upstream) {
                git_graph_ahead_behind(&branch.ahead, &branch.behind, repository, local, remote)
            }
        }
        return branch
    }

    /// Like git: another branch would make the unfinished merge meaningless.
    private func refuseDuringMerge(_ repository: OpaquePointer) throws {
        guard git_repository_state(repository) == GIT_REPOSITORY_STATE_NONE.rawValue else {
            throw GitError.mergeInProgress
        }
    }

    /// Changes the files and the index to `commit`. Uncommitted changes move
    /// along; when one would be overwritten, nothing changes at all.
    private func checkOut(_ commit: OpaquePointer, in repository: OpaquePointer) throws {
        try refuseOverwritingStagedChanges(with: commit, in: repository)
        var options = git_checkout_options()
        try check(git_checkout_options_init(&options, UInt32(GIT_CHECKOUT_OPTIONS_VERSION)))
        options.checkout_strategy = GIT_CHECKOUT_SAFE.rawValue
        try check(git_checkout_tree(repository, commit, &options))
    }

    /// libgit2 only compares the files on disk, so it would replace a staged
    /// change of which the file itself was changed back.
    private func refuseOverwritingStagedChanges(with commit: OpaquePointer, in repository: OpaquePointer) throws {
        guard let head = try? make({ git_repository_head($0, repository) }) else { return }
        defer { git_reference_free(head) }
        let headCommit = try peelToCommit(head)
        defer { git_commit_free(headCommit) }
        let current = try make { git_commit_tree($0, headCommit) }
        defer { git_tree_free(current) }
        let target = try make { git_commit_tree($0, commit) }
        defer { git_tree_free(target) }

        let staged = try make { git_diff_tree_to_index($0, repository, current, nil, nil) }
        defer { git_diff_free(staged) }
        guard git_diff_num_deltas(staged) > 0 else { return }
        let different = try make { git_diff_tree_to_tree($0, repository, current, target, nil) }
        defer { git_diff_free(different) }
        guard paths(in: staged).isDisjoint(with: paths(in: different)) else {
            throw GitError.localChangesWouldBeOverwritten
        }
    }

    private func paths(in diff: OpaquePointer) -> Set<String> {
        Set((0..<git_diff_num_deltas(diff)).compactMap { index in
            git_diff_get_delta(diff, index)?.pointee.new_file.path.map { String(cString: $0) }
        })
    }
}
