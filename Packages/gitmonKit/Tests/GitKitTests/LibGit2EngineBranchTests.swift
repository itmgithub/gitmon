//
//  LibGit2EngineBranchTests.swift
//  GitKitTests
//
//  Listing, creating, switching and fetching branches.
//

import Foundation
import Testing
@testable import GitKit

extension LibGit2EngineTests {

    /// Changes one file and commits it.
    @discardableResult
    private func commit(_ text: String, to path: String, in copy: URL) async throws -> GitCommitInfo {
        try write(text, to: path, in: copy)
        try await engine.addAll(at: copy)
        return try await engine.commit(message: text, author: author, at: copy)
    }

    private func current(_ copy: URL) async throws -> String? { try await engine.repositoryInfo(at: copy).branch }

    /// A clone with `main` and `feature`, which differ in README.md.
    private func cloneWithTwoBranches() async throws -> (copy: URL, main: String) {
        try await seedRemote()
        let copy = try await clone("copy")
        let main = try #require(try await current(copy))
        try await engine.createBranch(named: "feature", at: copy)
        try await commit("feature", to: "README.md", in: copy)
        try await engine.switchBranch(to: main, at: copy)
        return (copy, main)
    }

    // MARK: - Create and switch

    @Test func newBranchStartsHereAndKeepsChanges() async throws {
        try await seedRemote()
        let copy = try await clone("copy")
        try write("changed", to: "README.md", in: copy)
        try await engine.createBranch(named: "feature/one", at: copy)
        #expect(try await current(copy) == "feature/one")
        #expect(try read("README.md", in: copy) == "changed")
        let branch = try #require(try await engine.branches(at: copy).first { $0.isCurrent })
        #expect(branch.name == "feature/one")
        #expect(branch.upstream == nil)
        #expect(branch.isUnpushed)
    }

    @Test func switchingChangesTheFiles() async throws {
        let (copy, main) = try await cloneWithTwoBranches()
        #expect(try read("README.md", in: copy) == "hello\n")
        try await engine.switchBranch(to: "feature", at: copy)
        #expect(try read("README.md", in: copy) == "feature")
        #expect(try await engine.status(at: copy).isEmpty)
        #expect(try await current(copy) == "feature")
        #expect(try await engine.branches(at: copy).map(\.displayName) == ["feature", main, "origin/\(main)"])
    }

    @Test func newBranchWithoutCommits() async throws {
        let copy = try await clone("copy")
        try write("first", to: "a.txt", in: copy)
        try await engine.createBranch(named: "start", at: copy)
        #expect(try await current(copy) == "start")
        #expect(try await engine.branches(at: copy).isEmpty)
        try await commit("first", to: "a.txt", in: copy)
        #expect(try await engine.branches(at: copy).map(\.name) == ["start"])
    }

    @Test(arguments: ["", "with space", "-x", "a..b", "x.lock", "HEAD"])
    func refusesInvalidName(_ name: String) async throws {
        try await seedRemote()
        let copy = try await clone("copy")
        await #expect(throws: GitError.invalidBranchName(name)) { try await engine.createBranch(named: name, at: copy) }
    }

    // MARK: - Never lose changes

    @Test func switchingTakesOtherChangesAlong() async throws {
        let (copy, _) = try await cloneWithTwoBranches()
        try write("new", to: "new.txt", in: copy)
        try write("staged", to: "staged.txt", in: copy)
        try await engine.add(paths: ["staged.txt"], at: copy)
        try await engine.switchBranch(to: "feature", at: copy)
        #expect(try await engine.status(at: copy) == [
            GitFileStatus(path: "new.txt", staged: nil, unstaged: .untracked),
            GitFileStatus(path: "staged.txt", staged: .added, unstaged: nil),
        ])
    }

    @Test(arguments: ["changed", "staged", "staged and changed back"])
    func switchingNeverOverwritesChanges(_ kind: String) async throws {
        let (copy, main) = try await cloneWithTwoBranches()
        try write("mine", to: "README.md", in: copy)
        if kind != "changed" { try await engine.add(paths: ["README.md"], at: copy) }
        if kind == "staged and changed back" { try write("hello\n", to: "README.md", in: copy) }
        let before = try await engine.status(at: copy)
        await #expect(throws: GitError.localChangesWouldBeOverwritten) {
            try await engine.switchBranch(to: "feature", at: copy)
        }
        #expect(try await engine.status(at: copy) == before)
        #expect(try await current(copy) == main)
    }

    @Test func switchingNeverOverwritesAnUntrackedFile() async throws {
        let (copy, main) = try await cloneWithTwoBranches()
        try await engine.switchBranch(to: "feature", at: copy)
        try await commit("theirs", to: "extra.txt", in: copy)
        try await engine.switchBranch(to: main, at: copy)
        try write("mine", to: "extra.txt", in: copy)
        await #expect(throws: GitError.localChangesWouldBeOverwritten) {
            try await engine.switchBranch(to: "feature", at: copy)
        }
        #expect(try read("extra.txt", in: copy) == "mine")
    }

    @Test func refusesDuringMerge() async throws {
        let (copy, main) = try await cloneWithTwoBranches()
        let other = try await clone("other")
        try await commit("theirs", to: "README.md", in: other)
        try await engine.push(at: other, options: GitRemoteOptions())
        try await commit("ours", to: "README.md", in: copy)
        await #expect(throws: GitError.mergeConflicts(paths: ["README.md"])) {
            try await engine.pull(at: copy, author: author, options: GitRemoteOptions())
        }
        await #expect(throws: GitError.mergeInProgress) { try await engine.switchBranch(to: "feature", at: copy) }
        await #expect(throws: GitError.mergeInProgress) { try await engine.createBranch(named: "x", at: copy) }
        #expect(try await current(copy) == main)
    }

    // MARK: - Branches on the server

    @Test func fetchesAndFollowsBranchOfTheServer() async throws {
        let (first, main) = try await cloneWithTwoBranches()
        let second = try await clone("second")
        try await engine.switchBranch(to: "feature", at: first)
        try await engine.push(at: first, options: GitRemoteOptions())
        #expect(try await engine.branches(at: second).contains { $0.name == "feature" } == false)

        try await engine.fetch(at: second, options: GitRemoteOptions())
        #expect(try await current(second) == main)
        #expect(try read("README.md", in: second) == "hello\n")
        await #expect(throws: GitError.branchExists("feature")) {
            try await engine.createBranch(named: "feature", at: second)
        }
        try await engine.switchBranch(to: "feature", at: second)
        #expect(try read("README.md", in: second) == "feature")

        // It follows the server from now on.
        try await commit("more", to: "README.md", in: first)
        try await engine.push(at: first, options: GitRemoteOptions())
        try await engine.fetch(at: second, options: GitRemoteOptions())
        let branch = try #require(try await engine.branches(at: second).first { $0.isCurrent })
        #expect(branch.upstream == "origin/feature")
        #expect(branch.behind == 1)
        #expect(!branch.isUnpushed)
        try await engine.pull(at: second, author: author, options: GitRemoteOptions())
        #expect(try read("README.md", in: second) == "more")
    }

    // MARK: - History

    @Test func historyOfAllBranches() async throws {
        let (copy, _) = try await cloneWithTwoBranches()
        try await commit("on main", to: "main.txt", in: copy)
        let one = try await engine.log(at: copy, scope: .currentBranch, skip: 0, limit: 10)
        let all = try await engine.log(at: copy, scope: .allBranches, skip: 0, limit: 10)
        #expect(one.map(\.summary) == ["on main", "Initial commit"])
        #expect(Set(all.map(\.summary)) == ["on main", "feature", "Initial commit"])
        #expect(all.last?.summary == "Initial commit")
    }
}
