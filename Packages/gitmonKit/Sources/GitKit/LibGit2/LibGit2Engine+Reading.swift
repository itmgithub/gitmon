//
//  LibGit2Engine+Reading.swift
//  GitKit
//
//  Read-only operations: repository information, status, history and the files
//  changed by a commit.
//

import Foundation
import Clibgit2

extension LibGit2Engine {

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

    public func log(at directory: URL, scope: GitLogScope, skip: Int, limit: Int) async throws -> [GitCommitInfo] {
        try await perform {
            try self.withRepository(at: directory) { repository in
                // An unborn branch has no history (and revwalk would fail).
                guard git_repository_is_empty(repository) != 1, limit > 0 else { return [] }

                let walker = try make { git_revwalk_new($0, repository) }
                defer { git_revwalk_free(walker) }
                try check(git_revwalk_sorting(walker, GIT_SORT_TOPOLOGICAL.rawValue | GIT_SORT_TIME.rawValue))
                switch scope {
                case .currentBranch:
                    try check(git_revwalk_push_head(walker))
                case .allBranches:
                    // HEAD itself too, for when no branch is checked out.
                    if git_repository_head_unborn(repository) == 0 { try check(git_revwalk_push_head(walker)) }
                    try check(git_revwalk_push_glob(walker, "refs/heads/*"))
                    try check(git_revwalk_push_glob(walker, "refs/remotes/\(self.remoteName)/*"))
                }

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
