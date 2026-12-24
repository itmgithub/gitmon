//
//  AppDependencies+EmbeddedPasswords.swift
//  gitmon
//
//  v1.0 stored a remote URL with a password (`https://user:token@host/…`)
//  as entered: readable in `repositories.json` and in the clone. This
//  moves such passwords to the Keychain. It runs at every start and does
//  nothing when there is nothing to move, so a failure is retried.
//

import Foundation
import GitKit

extension AppDependencies {

    func secureEmbeddedPasswords() async {
        guard repositoryStore.loadError == nil else { return }
        for configuration in repositoryStore.repositories {
            moveEmbeddedPassword(in: configuration.remoteURL, of: configuration.id)
        }
        for configuration in repositoryStore.repositories where hasWorkingCopy(for: configuration.id) {
            await secureClone(of: configuration.id)
        }
    }

    /// Moves the password in the remote URL of the clone.
    private func secureClone(of id: UUID) async {
        let directory = workspace.workingCopyURL(for: id)
        guard let url = try? await gitEngine.remoteURL(at: directory),
              let remote = RemoteURL(url), remote.password != nil,
              // A clone of another server than configured keeps its URL: its
              // password does not belong to this configuration.
              let configured = repositoryStore.repository(with: id).flatMap({ RemoteURL($0.remoteURL) }),
              configured.isSameServer(as: remote),
              moveEmbeddedPassword(in: url, of: id) else { return }
        try? await gitEngine.setRemoteURL(RemoteURL.removingPassword(from: url), at: directory)
    }

    /// Stores the password in `url` in the Keychain and removes it from the
    /// configuration.
    /// - Returns: `true` when the password is safe and may be removed from `url`.
    @discardableResult
    private func moveEmbeddedPassword(in url: String, of id: UUID) -> Bool {
        guard let remote = RemoteURL(url), let password = remote.password,
              var configuration = repositoryStore.repository(with: id) else { return false }
        do {
            // A password the user entered in the form takes precedence.
            let stored = try credentialStore.secret(.password, for: id) ?? ""
            if stored.isEmpty { try credentialStore.setSecret(password, kind: .password, for: id) }
            if configuration.authentication == .none { configuration.authentication = .password }
            if configuration.username.isEmpty { configuration.username = remote.user ?? "" }
            configuration.remoteURL = RemoteURL.removingPassword(from: configuration.remoteURL)
            if configuration != repositoryStore.repository(with: id) { try repositoryStore.upsert(configuration) }
            return true
        } catch {
            return false // the URL is unchanged; tried again at the next start
        }
    }
}
