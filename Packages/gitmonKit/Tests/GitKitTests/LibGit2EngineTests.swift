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

    func clone(_ name: String) async throws -> URL {
        let directory = root.appendingPathComponent(name)
        try await engine.clone(remoteURL: remote.path, to: directory, options: GitRemoteOptions())
        return directory
    }

    func write(_ text: String, to path: String, in directory: URL) throws {
        try text.write(to: directory.appendingPathComponent(path), atomically: true, encoding: .utf8)
    }

    func read(_ path: String, in directory: URL) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(path), encoding: .utf8)
    }

    /// Creates a first commit on `main` in the remote via a helper clone.
    func seedRemote(file: String = "README.md", content: String = "hello\n") async throws {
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
