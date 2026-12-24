//
//  LibGit2EngineSyncTests.swift
//  GitKitTests
//
//  Pull and push between two clones of the same remote.
//

import Foundation
import Testing
@testable import GitKit

extension LibGit2EngineTests {

    @Test func pullFastForwards() async throws {
        try await seedRemote()
        let first = try await clone("first")
        let second = try await clone("second")

        try write("update\n", to: "README.md", in: second)
        try await engine.addAll(at: second)
        let commit = try await engine.commit(message: "Update", author: author, at: second)
        try await engine.push(at: second, options: GitRemoteOptions())

        let result = try await engine.pull(at: first, author: author, options: GitRemoteOptions())
        #expect(result == .fastForwarded(commit))
        #expect(try read("README.md", in: first) == "update\n")
        #expect(try await engine.pull(at: first, author: author, options: GitRemoteOptions()) == .upToDate)
    }

    @Test func pullMergesDivergedBranches() async throws {
        try await seedRemote()
        let first = try await clone("first")
        let second = try await clone("second")

        try write("other\n", to: "OTHER.md", in: second)
        try await engine.addAll(at: second)
        try await engine.commit(message: "Other", author: author, at: second)
        try await engine.push(at: second, options: GitRemoteOptions())

        try write("local\n", to: "LOCAL.md", in: first)
        try await engine.addAll(at: first)
        try await engine.commit(message: "Local", author: author, at: first)

        let result = try await engine.pull(at: first, author: author, options: GitRemoteOptions())
        guard case .merged = result else {
            Issue.record("Expected a merge, got \(result)")
            return
        }
        #expect(try read("OTHER.md", in: first) == "other\n")
        #expect(try await engine.repositoryInfo(at: first).ahead == 2)
        try await engine.push(at: first, options: GitRemoteOptions())
    }

    @Test func conflictingPullLeavesMergeToResolve() async throws {
        try await seedRemote()
        let first = try await clone("first")
        let second = try await clone("second")

        try write("theirs\n", to: "README.md", in: second)
        try await engine.addAll(at: second)
        try await engine.commit(message: "Theirs", author: author, at: second)
        try await engine.push(at: second, options: GitRemoteOptions())

        try write("ours\n", to: "README.md", in: first)
        try await engine.addAll(at: first)
        try await engine.commit(message: "Ours", author: author, at: first)

        await #expect(throws: GitError.mergeConflicts(paths: ["README.md"])) {
            try await engine.pull(at: first, author: author, options: GitRemoteOptions())
        }
        #expect(try await engine.repositoryInfo(at: first).isMerging)
        #expect(try await engine.status(at: first).first?.unstaged == .conflicted)

        // Resolve, stage and commit.
        try write("resolved\n", to: "README.md", in: first)
        try await engine.add(paths: ["README.md"], at: first)
        try await engine.commit(message: "Merge", author: author, at: first)
        let info = try await engine.repositoryInfo(at: first)
        #expect(!info.isMerging)
        #expect(info.behind == 0)
    }

    @Test func pushIsRejectedWhenBehind() async throws {
        try await seedRemote()
        let first = try await clone("first")
        let second = try await clone("second")

        try write("a\n", to: "A.md", in: second)
        try await engine.addAll(at: second)
        try await engine.commit(message: "A", author: author, at: second)
        try await engine.push(at: second, options: GitRemoteOptions())

        try write("b\n", to: "B.md", in: first)
        try await engine.addAll(at: first)
        try await engine.commit(message: "B", author: author, at: first)
        await #expect(throws: GitError.self) {
            try await engine.push(at: first, options: GitRemoteOptions())
        }
    }
}
