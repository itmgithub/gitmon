//
//  RepositorySessionTests.swift
//  gitmonTests
//

import Foundation
import Testing
import GitKit
@testable import gitmon

/// Running git operations for one repository.
@Suite("Repository session")
struct RepositorySessionTests {

    private let repository = RepositoryConfiguration.https()
    private let app: TestApp
    private let session: RepositorySession

    init() {
        app = TestApp([repository])
        session = app.dependencies.session(for: repository)
    }

    // MARK: - Clone

    @Test func clones() async {
        await session.clone()
        #expect(session.hasWorkingCopy)
        #expect(session.alert == nil)
        #expect(session.info?.branch == "main")
        #expect(app.engine.with { $0.clonedURL } == repository.remoteURL)
    }

    @Test func failedCloneLeavesNothingBehind() async {
        app.engine.with { $0.failure = .network(.offline, detail: "") }
        await session.clone()
        #expect(!session.hasWorkingCopy)
        #expect(session.alert != nil)
        #expect(!session.isBusy)
        #expect(!FileManager.default.fileExists(atPath: app.workspace.workingCopyURL(for: repository.id).path))
    }

    @Test func failedForcedCloneKeepsTheLocalFiles() async throws {
        try app.makeWorkingCopy(of: repository)
        app.engine.with { $0.failure = .network(.offline, detail: "") }
        await session.forceClone()
        #expect(app.readme(of: repository) == "local")
        #expect(!FileManager.default.fileExists(atPath: app.workspace.temporaryCloneURL(for: repository.id).path))
        app.engine.with { $0.failure = nil }
        await session.forceClone()
        #expect(app.readme(of: repository) == "cloned")
    }

    /// An open screen used to keep the settings it started with.
    @Test func usesSettingsThatWereChangedElsewhere() async throws {
        var changed = repository
        changed.remoteURL = "https://example.com/moved.git"
        try app.store.upsert(changed)
        #expect(session.configuration == changed)
        await session.clone()
        #expect(app.engine.with { $0.clonedURL } == changed.remoteURL)
    }

    // MARK: - Commit

    @Test func commitsAsTheConfiguredAuthor() async throws {
        var changed = repository
        changed.authorName = "Ada"
        changed.authorEmail = "ada@example.com"
        try app.store.upsert(changed)
        #expect(await session.commit(message: "one", stageAllChanges: true))
        #expect(await session.commit(message: "two", stageAllChanges: false))
        #expect(app.engine.calls == ["add all", "commit one", "commit two"])
        #expect(app.engine.with { $0.author } == GitSignature(name: "Ada", email: "ada@example.com"))
    }

    // MARK: - One operation at a time

    @Test func refusesSecondOperationAndDeletingWhileBusy() async throws {
        let (stream, release) = AsyncStream<Void>.makeStream()
        app.engine.with { $0.waitWhileConnected = { for await _ in stream {} } }
        let push = Task { await session.push() }
        try #require(await eventually { app.engine.calls == ["push"] })

        await session.pull()
        #expect(app.engine.calls == ["push"])
        #expect(throws: RepositoryDeletionError.operationInProgress) {
            try app.dependencies.deleteRepository(repository.id)
        }
        #expect(app.store.repositories == [repository])

        release.finish()
        await push.value
        #expect(!session.isBusy)
    }

    @Test func deletingRemovesFilesSecretsAndSettings() throws {
        let other = RepositoryConfiguration.https()
        try app.store.upsert(other)
        for item in [repository, other] {
            try app.makeWorkingCopy(of: item)
            for kind in SecretKind.allCases { try app.credentials.setSecret("s", kind: kind, for: item.id) }
        }
        try app.dependencies.deleteRepository(repository.id)
        #expect(app.store.repositories == [other])
        #expect(!app.dependencies.hasWorkingCopy(for: repository.id))
        for kind in SecretKind.allCases { #expect(try app.credentials.secret(kind, for: repository.id) == nil) }
        // The other repository is untouched.
        #expect(app.readme(of: other) == "local")
        #expect(try app.credentials.secret(.password, for: other.id) == "s")
    }

    // MARK: - Status

    @Test func derivesChangesFromStatus() async throws {
        try app.makeWorkingCopy(of: repository)
        app.engine.with {
            $0.statuses = [
                GitFileStatus(path: "src/b10.txt", staged: .added, unstaged: nil),
                GitFileStatus(path: "src/b9.txt", staged: nil, unstaged: .modified),
            ]
        }
        await session.refresh()
        #expect(session.changes.map(\.path) == ["src/b9.txt", "src/b10.txt"])
        #expect(session.hasUnstagedChanges)
        #expect(session.directoryContainsChanges("src"))
        #expect(!session.directoryContainsChanges("sr"))
    }
}
