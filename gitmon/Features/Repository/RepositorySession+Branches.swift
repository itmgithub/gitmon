//
//  RepositorySession+Branches.swift
//  gitmon
//
//  Branches: the lists shown to the user and the operations on them.
//

import Foundation
import GitKit

extension RepositorySession {

    // MARK: - Lists

    var localBranches: [GitBranch] { branches.filter { !$0.isRemote } }

    /// Branches on the server that have no local branch yet.
    var serverOnlyBranches: [GitBranch] {
        let local = Set(localBranches.map(\.name))
        return branches.filter { $0.isRemote && !local.contains($0.name) }
    }

    /// Other branches than the current one with commits that may exist only
    /// in this clone. A forced clone would lose them.
    var otherUnpushedBranches: [GitBranch] {
        branches.filter { $0.isUnpushed && !$0.isCurrent }
    }

    // MARK: - Operations

    /// Asks the server for its branches and commits; changes no files.
    func fetch() async {
        await run(.fetching) {
            try await self.engine.fetch(at: self.files.rootDirectory, options: try await self.makeRemoteOptions())
        }
    }

    func switchBranch(to branch: GitBranch) async {
        guard !branch.isCurrent else { return }
        await run(.switching) {
            try await self.engine.switchBranch(to: branch.name, at: self.files.rootDirectory)
            self.notice = L10n.tr("notice.switched", branch.name)
        }
    }

    /// Creates a branch at the current commit and switches to it.
    func createBranch(named name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        await run(.switching) {
            try await self.engine.createBranch(named: name, at: self.files.rootDirectory)
            self.notice = L10n.tr("notice.branchCreated", name)
        }
    }
}
