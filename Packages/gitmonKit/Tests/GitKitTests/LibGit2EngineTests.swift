//
//  LibGit2EngineTests.swift
//  GitKitTests
//
//  End-to-end tests of the libgit2 engine against a bare repository on the
//  local file system, which libgit2 treats as a regular remote.
//

import Foundation
import Testing
import Clibgit2
@testable import GitKit

@Suite("LibGit2Engine", .serialized)
struct LibGit2EngineTests {

    let engine = LibGit2Engine()
    let author = GitSignature(name: "Test", email: "test@example.com")
    let root: URL
    let remote: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("GitKitTests-\(UUID().uuidString)")
        remote = root.appendingPathComponent("remote.git")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var repository: OpaquePointer?
        #expect(git_repository_init(&repository, remote.path, 1) == 0)
        git_repository_free(repository)
    }

    // MARK: Helpers

    private func clone(_ name: String) async throws -> URL {
        let directory = root.appendingPathComponent(name)
        try await engine.clone(remoteURL: remote.path, to: directory, options: GitRemoteOptions())
        return directory
    }

    private func write(_ text: String, to path: String, in directory: URL) throws {
        try text.write(to: directory.appendingPathComponent(path), atomically: true, encoding: .utf8)
    }

    private func read(_ path: String, in directory: URL) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(path), encoding: .utf8)
    }

    /// Creates a first commit on `main` in the remote via a helper clone.
    private func seedRemote(file: String = "README.md", content: String = "hello\n") async throws {
        let seed = try await clone("seed")
        try write(content, to: file, in: seed)
        try await engine.addAll(at: seed)
        try await engine.commit(message: "Initial commit", author: author, at: seed)
        try await engine.push(at: seed, options: GitRemoteOptions())
    }

    // MARK: Tests

    @Test func cloneOfEmptyRepositoryHasNoCommits() async throws {
        let copy = try await clone("copy")
        let info = try await engine.repositoryInfo(at: copy)
        #expect(info.isEmpty)
        #expect(info.headCommit == nil)
        #expect(info.remoteURL == remote.path)
    }

    @Test func addCommitAndPushRoundTrip() async throws {
        let first = try await clone("first")
        try write("hello\n", to: "README.md", in: first)

        var status = try await engine.status(at: first)
        #expect(status == [GitFileStatus(path: "README.md", staged: nil, unstaged: .untracked)])

        try await engine.add(paths: ["README.md"], at: first)
        status = try await engine.status(at: first)
        #expect(status == [GitFileStatus(path: "README.md", staged: .added, unstaged: nil)])

        let commit = try await engine.commit(message: "Add readme", author: author, at: first)
        #expect(commit.summary == "Add readme")
        #expect(commit.authorName == "Test")
        #expect(try await engine.status(at: first).isEmpty)

        try await engine.push(at: first, options: GitRemoteOptions())
        let info = try await engine.repositoryInfo(at: first)
        #expect(info.headCommit?.id == commit.id)
        #expect(info.upstreamBranch != nil)
        #expect(info.ahead == 0)

        let second = try await clone("second")
        #expect(try read("README.md", in: second) == "hello\n")
        #expect(try await engine.repositoryInfo(at: second).headCommit?.id == commit.id)
    }

    @Test func commitWithoutChangesFails() async throws {
        try await seedRemote()
        let copy = try await clone("copy")
        await #expect(throws: GitError.nothingToCommit) {
            try await engine.commit(message: "Nothing", author: author, at: copy)
        }
    }

    @Test func modifiedFileIsReportedAndStaged() async throws {
        try await seedRemote()
        let copy = try await clone("copy")
        try write("changed\n", to: "README.md", in: copy)
        #expect(try await engine.status(at: copy).first?.unstaged == .modified)
        try await engine.add(paths: ["README.md"], at: copy)
        #expect(try await engine.status(at: copy).first?.staged == .modified)
    }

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

    @Test func deletedFileIsStagedByAddAll() async throws {
        try await seedRemote()
        let copy = try await clone("copy")
        try FileManager.default.removeItem(at: copy.appendingPathComponent("README.md"))
        try await engine.addAll(at: copy)
        #expect(try await engine.status(at: copy) == [GitFileStatus(path: "README.md", staged: .deleted, unstaged: nil)])
    }

    @Test func openingNonRepositoryFails() async {
        await #expect(throws: GitError.notARepository) {
            try await engine.status(at: root.appendingPathComponent("missing"))
        }
    }
}

// MARK: - Log

extension LibGit2EngineTests {

    @Test func logOfEmptyRepositoryIsEmpty() async throws {
        let copy = try await clone("copy")
        #expect(try await engine.log(at: copy, skip: 0, limit: 10).isEmpty)
    }

    @Test func logListsCommitsNewestFirstWithPaging() async throws {
        let copy = try await clone("copy")
        var created: [GitCommitInfo] = []
        for number in 1...3 {
            try write("\(number)\n", to: "file.txt", in: copy)
            try await engine.addAll(at: copy)
            created.append(try await engine.commit(message: "Commit \(number)", author: author, at: copy))
        }
        let all = try await engine.log(at: copy, skip: 0, limit: 10)
        #expect(all.map(\.summary) == ["Commit 3", "Commit 2", "Commit 1"])
        #expect(all.first?.parentIDs == [created[1].id])
        #expect(all.last?.parentIDs == [])

        let page = try await engine.log(at: copy, skip: 1, limit: 1)
        #expect(page.map(\.id) == [created[1].id])
    }

    @Test func changesOfCommitAreListed() async throws {
        let copy = try await clone("copy")
        try write("a\n", to: "a.txt", in: copy)
        try write("b\n", to: "b.txt", in: copy)
        try await engine.addAll(at: copy)
        let first = try await engine.commit(message: "First", author: author, at: copy)
        #expect(try await engine.changes(inCommit: first.id, at: copy) == [
            GitCommitChange(path: "a.txt", change: .added),
            GitCommitChange(path: "b.txt", change: .added),
        ])

        try write("changed\n", to: "a.txt", in: copy)
        try FileManager.default.removeItem(at: copy.appendingPathComponent("b.txt"))
        try await engine.addAll(at: copy)
        let second = try await engine.commit(message: "Second", author: author, at: copy)
        #expect(try await engine.changes(inCommit: second.id, at: copy) == [
            GitCommitChange(path: "a.txt", change: .modified),
            GitCommitChange(path: "b.txt", change: .deleted),
        ])
    }
}
