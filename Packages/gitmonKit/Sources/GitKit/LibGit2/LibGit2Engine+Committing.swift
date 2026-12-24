//
//  LibGit2Engine+Committing.swift
//  GitKit
//
//  Staging and committing.
//

import Foundation
import Clibgit2

extension LibGit2Engine {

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

    // MARK: - Commit helper

    /// Writes the index as a tree and commits it on HEAD. When a merge is in
    /// progress, the merge heads become additional parents and the merge state
    /// is cleaned up afterwards.
    func createCommit(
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
}
