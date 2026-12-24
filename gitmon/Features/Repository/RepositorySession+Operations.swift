//
//  RepositorySession+Operations.swift
//  gitmon
//
//  The git operations the user can start. Each one goes through `run`.
//

import Foundation
import GitKit

extension RepositorySession {

    // MARK: - Git operations

    func clone() async {
        await run(.cloning) {
            try self.workspace.prepareForClone(self.repositoryID)
            do {
                try await self.engine.clone(
                    remoteURL: self.configuration.remoteURL,
                    to: self.files.rootDirectory,
                    options: try await self.makeRemoteOptions()
                )
            } catch {
                try? self.workspace.removeWorkingCopy(for: self.repositoryID)
                throw error
            }
            self.notice = L10n.tr("notice.cloned")
        }
    }

    func pull() async {
        await run(.pulling) {
            let result = try await self.engine.pull(
                at: self.files.rootDirectory, author: self.configuration.signature, options: try await self.makeRemoteOptions()
            )
            switch result {
            case .upToDate: self.notice = L10n.tr("notice.upToDate")
            case let .fastForwarded(commit): self.notice = L10n.tr("notice.fastForwarded", commit.shortID)
            case .merged: self.notice = L10n.tr("notice.merged")
            }
        }
    }

    func push() async {
        await run(.pushing) {
            try await self.engine.push(at: self.files.rootDirectory, options: try await self.makeRemoteOptions())
            self.notice = L10n.tr("notice.pushed", self.info?.branch ?? "")
        }
    }

    /// Forced clone: replaces the working copy with a fresh clone of the
    /// remote, discarding all local changes and commits that were not pushed.
    ///
    /// The new clone is made in a temporary directory first; the current
    /// working copy is only replaced when the clone succeeded, so a failing
    /// network connection never leaves the user without files.
    func forceClone() async {
        await run(.cloning) {
            let temporary = try self.workspace.prepareTemporaryClone(for: self.repositoryID)
            do {
                try await self.engine.clone(
                    remoteURL: self.configuration.remoteURL, to: temporary, options: try await self.makeRemoteOptions()
                )
            } catch {
                try? FileManager.default.removeItem(at: temporary)
                throw error
            }
            try self.workspace.replaceWorkingCopy(of: self.repositoryID, with: temporary)
            self.notice = L10n.tr("notice.recloned")
        }
    }

    /// `git add` for the given paths.
    func stage(_ paths: [String]) async {
        await run(.staging) {
            try await self.engine.add(paths: paths, at: self.files.rootDirectory)
            self.notice = L10n.tr("notice.staged")
        }
    }

    /// `git add -A`.
    func stageAll() async {
        await run(.staging) {
            try await self.engine.addAll(at: self.files.rootDirectory)
            self.notice = L10n.tr("notice.staged")
        }
    }

    /// Commits with `message`, optionally staging all changes first.
    /// - Returns: `true` when the commit was created.
    @discardableResult
    func commit(message: String, stageAllChanges: Bool) async -> Bool {
        await run(.committing) {
            if stageAllChanges {
                try await self.engine.addAll(at: self.files.rootDirectory)
            }
            let commit = try await self.engine.commit(
                message: message, author: self.configuration.signature, at: self.files.rootDirectory
            )
            self.notice = L10n.tr("notice.committed", commit.shortID)
        }
    }
}
