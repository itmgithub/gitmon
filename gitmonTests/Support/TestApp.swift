//
//  TestApp.swift
//  gitmonTests
//

import Foundation
import GitKit
@testable import gitmon

/// The app's services on top of fakes, with a temporary folder that is
/// removed when the test is done. Never touches the Keychain or the files of
/// the app that hosts the tests.
final class TestApp {

    let engine = FakeGitEngine()
    let directory: URL
    let dependencies: AppDependencies

    var store: RepositoryStore { dependencies.repositoryStore }
    var credentials: CredentialStoring { dependencies.credentialStore }
    var workspace: Workspace { dependencies.workspace }

    init(_ repositories: [RepositoryConfiguration] = [], credentials: CredentialStoring = InMemoryCredentialStore()) {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("gitmonTests-\(UUID().uuidString)")
        dependencies = AppDependencies(
            repositoryStore: RepositoryStore(persistence: InMemoryRepositoryPersistence(repositories)),
            credentialStore: credentials,
            workspace: Workspace(rootDirectory: directory.appendingPathComponent("WorkingCopies")),
            gitEngine: engine,
            localization: .shared
        )
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    /// Writes a working copy with one file, as if it was cloned earlier.
    func makeWorkingCopy(of repository: RepositoryConfiguration, readme: String = "local") throws {
        let root = workspace.workingCopyURL(for: repository.id)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(".git"), withIntermediateDirectories: true
        )
        try Data(readme.utf8).write(to: root.appendingPathComponent("README.md"))
    }

    func readme(of repository: RepositoryConfiguration) -> String? {
        try? String(contentsOf: workspace.workingCopyURL(for: repository.id).appendingPathComponent("README.md"), encoding: .utf8)
    }
}

extension RepositoryConfiguration {
    /// A public repository over HTTPS.
    static func https(_ url: String = "https://example.com/org/repo.git") -> RepositoryConfiguration {
        RepositoryConfiguration(name: "repo", remoteURL: url, authentication: .none)
    }

    /// A repository over SSH with a key.
    static func ssh(savesPassphrase: Bool = true) -> RepositoryConfiguration {
        RepositoryConfiguration(
            name: "repo", remoteURL: "ssh://git@example.com/org/repo.git", authentication: .sshKey,
            username: "git", savesPassphrase: savesPassphrase
        )
    }
}

/// Lets other tasks run until `condition` holds.
/// - Returns: `false` when that does not happen within five seconds.
func eventually(_ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(5)
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}
