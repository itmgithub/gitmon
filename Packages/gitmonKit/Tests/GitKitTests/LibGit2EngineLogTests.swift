//
//  LibGit2EngineLogTests.swift
//  GitKitTests
//
//  History and the files changed by a commit.
//

import Foundation
import Testing
@testable import GitKit

extension LibGit2EngineTests {

    @Test func logOfEmptyRepositoryIsEmpty() async throws {
        let copy = try await clone("copy")
        #expect(try await engine.log(at: copy, scope: .currentBranch, skip: 0, limit: 10).isEmpty)
    }

    @Test func logListsCommitsNewestFirstWithPaging() async throws {
        let copy = try await clone("copy")
        var created: [GitCommitInfo] = []
        for number in 1...3 {
            try write("\(number)\n", to: "file.txt", in: copy)
            try await engine.addAll(at: copy)
            created.append(try await engine.commit(message: "Commit \(number)", author: author, at: copy))
        }
        let all = try await engine.log(at: copy, scope: .currentBranch, skip: 0, limit: 10)
        #expect(all.map(\.summary) == ["Commit 3", "Commit 2", "Commit 1"])
        #expect(all.first?.parentIDs == [created[1].id])
        #expect(all.last?.parentIDs == [])

        let page = try await engine.log(at: copy, scope: .currentBranch, skip: 1, limit: 1)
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
