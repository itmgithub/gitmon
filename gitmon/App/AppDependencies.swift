//
//  AppDependencies.swift
//  gitmon
//

import Foundation
import Observation
import GitKit

/// Composition root: creates the services once and hands them to the views
/// through the SwiftUI environment (dependency injection).
///
/// Views never create services themselves, which keeps them testable and
/// makes it easy to replace an implementation (for example the git engine)
/// in one place.
@Observable
final class AppDependencies {

    let repositoryStore: RepositoryStore
    let localization: LocalizationManager
    @ObservationIgnored let credentialStore: CredentialStoring
    @ObservationIgnored let workspace: Workspace
    @ObservationIgnored let gitEngine: GitEngine

    /// One session per repository, kept alive while the app runs so that a
    /// running operation survives navigating away from its screen.
    @ObservationIgnored private var sessions: [UUID: RepositorySession] = [:]

    init(
        repositoryStore: RepositoryStore, credentialStore: CredentialStoring, workspace: Workspace,
        gitEngine: GitEngine, localization: LocalizationManager
    ) {
        self.repositoryStore = repositoryStore
        self.credentialStore = credentialStore
        self.workspace = workspace
        self.gitEngine = gitEngine
        self.localization = localization
    }

    /// The production configuration.
    static func live() -> AppDependencies {
        let workspace = Workspace.applicationSupport
        let configurationFile = workspace.rootDirectory
            .deletingLastPathComponent()
            .appendingPathComponent("repositories.json")
        return AppDependencies(
            repositoryStore: RepositoryStore(persistence: JSONFileRepositoryPersistence(fileURL: configurationFile)),
            credentialStore: KeychainCredentialStore(),
            workspace: workspace,
            gitEngine: LibGit2Engine(),
            localization: .shared
        )
    }

    /// In-memory configuration for SwiftUI previews. Git calls return the
    /// sample data of ``PreviewGitEngine``.
    static func preview(_ repositories: [RepositoryConfiguration] = []) -> AppDependencies {
        AppDependencies(
            repositoryStore: RepositoryStore(persistence: InMemoryRepositoryPersistence(repositories)),
            credentialStore: InMemoryCredentialStore(),
            workspace: Workspace(rootDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("Preview")),
            gitEngine: PreviewGitEngine(),
            localization: .shared
        )
    }

    /// `true` when the repository has been cloned.
    func hasWorkingCopy(for id: UUID) -> Bool {
        workspace.hasWorkingCopy(for: id)
    }

    /// Returns the (cached) session of a repository.
    func session(for configuration: RepositoryConfiguration) -> RepositorySession {
        if let session = sessions[configuration.id] { return session }
        let session = RepositorySession(
            configuration: configuration, engine: gitEngine, store: repositoryStore,
            credentials: credentialStore, workspace: workspace
        )
        sessions[configuration.id] = session
        return session
    }

    /// Removes a repository: its configuration, its secrets in the Keychain
    /// and the complete working copy (all files, including changes that were
    /// not pushed). The remote repository is not touched.
    ///
    /// - Throws: ``RepositoryDeletionError/operationInProgress`` while a git
    ///   operation (for example a clone) is still running.
    func deleteRepository(_ id: UUID) throws {
        if sessions[id]?.isBusy == true { throw RepositoryDeletionError.operationInProgress }
        sessions[id] = nil
        try credentialStore.removeAllSecrets(for: id)
        try workspace.removeWorkingCopy(for: id)
        try repositoryStore.remove(id: id)
        UserDefaults.standard.removeObject(forKey: RepositoryInfoSection.expansionKey(for: id))
    }
}

/// Why a repository could not be deleted.
enum RepositoryDeletionError: Error {
    case operationInProgress
}
