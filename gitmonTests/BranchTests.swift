//
//  BranchTests.swift
//  gitmonTests
//

import Foundation
import Testing
import GitKit
@testable import gitmon

/// Branches in the session, and the history of all branches.
@Suite("Branches")
struct BranchTests {

    private let repository = RepositoryConfiguration.https()
    private let app: TestApp
    private let session: RepositorySession

    private let branches = [
        GitBranch(name: "done", commit: .sample(1), upstream: "origin/done"),
        GitBranch(name: "main", isCurrent: true, commit: .sample(3), upstream: "origin/main", ahead: 1),
        GitBranch(name: "new", commit: .sample(4)),
        GitBranch(name: "ahead", commit: .sample(5), upstream: "origin/ahead", ahead: 2),
        GitBranch(name: "main", isRemote: true, commit: .sample(2)),
        GitBranch(name: "theirs", isRemote: true, commit: .sample(6)),
    ]

    init() async throws {
        app = TestApp([repository])
        try app.makeWorkingCopy(of: repository)
        session = app.dependencies.session(for: repository)
        app.engine.with { [branches] in $0.branches = branches }
        await session.refresh()
    }

    @Test func separatesLocalAndServerBranches() {
        #expect(session.localBranches.map(\.name) == ["done", "main", "new", "ahead"])
        #expect(session.serverOnlyBranches.map(\.name) == ["theirs"])
    }

    /// The warning for the current branch is a separate one.
    @Test func knowsWhatAForcedCloneWouldLose() {
        #expect(session.otherUnpushedBranches.map(\.name) == ["new", "ahead"])
    }

    @Test func switchesOnlyToAnotherBranch() async {
        await session.switchBranch(to: branches[1])
        #expect(app.engine.calls.isEmpty)
        await session.switchBranch(to: branches[5])
        #expect(app.engine.calls == ["switch theirs"])
        #expect(session.notice == L10n.tr("notice.switched", "theirs"))
    }

    @Test func createsBranchWithoutSurroundingSpaces() async {
        await session.createBranch(named: " feature ")
        #expect(app.engine.calls == ["create feature"])
    }

    @Test func fetchReportsAFailure() async {
        await session.fetch()
        #expect(session.alert == nil)
        app.engine.with { $0.failure = .authenticationFailed }
        await session.fetch()
        #expect(app.engine.calls == ["fetch", "fetch"])
        #expect(session.alert != nil)
    }

    // MARK: - Diagram

    @Test func diagramHasARowForEveryCommit() async throws {
        app.engine.with { $0.commits = (0..<LogModel.pageSize + 5).map { .sample($0) } }
        let log = LogModel(session: session)
        log.scope = .allBranches
        await log.reload()
        await log.loadMore(after: try #require(log.commits.last))
        #expect(log.graphRows.count == LogModel.pageSize + 5)
        #expect(log.graphWidth == 1)
    }

    /// Choosing other branches while a page is loading must not mix them.
    @Test func reloadIgnoresAnEarlierPage() async {
        app.engine.with { $0.commits = [.sample(1), .sample(2)] }
        let log = LogModel(session: session)
        async let first: Void = log.reload()
        async let second: Void = log.reload()
        _ = await (first, second)
        #expect(log.commits.map(\.id) == [GitCommitInfo.sample(1).id, GitCommitInfo.sample(2).id])
        #expect(!log.isLoading)
    }
}
