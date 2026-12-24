//
//  RepositorySession+RemoteOptions.swift
//  gitmon
//
//  Credentials and libgit2 callbacks for network operations.
//

import Foundation
import GitKit

extension RepositorySession {

    /// Builds credentials and callbacks for a network operation.
    func makeRemoteOptions() async throws -> GitRemoteOptions {
        let credentials: GitCredentials
        switch configuration.authentication {
        case .none:
            credentials = .none
        case .password:
            credentials = .userPassword(
                username: configuration.username,
                password: try self.credentials.secret(.password, for: repositoryID) ?? ""
            )
        case .sshKey:
            guard let key = try self.credentials.secret(.privateKey, for: repositoryID) else {
                throw SessionError.missingPrivateKey
            }
            credentials = .sshKey(
                username: configuration.username,
                privateKey: key,
                publicKey: nil,
                passphrase: try await passphrase(for: key)
            )
        }

        // Trust on first use: the first host key is accepted and remembered,
        // later connections must present the same key.
        let recorder = HostKeyRecorder()
        hostKeyRecorder = recorder
        let trustedHost = configuration.trustedHostKey?.host
        let trustedFingerprint = configuration.trustedHostKey?.fingerprint
        let relay = ProgressRelay { [weak self] progress in self?.updateTransferProgress(progress) }

        return GitRemoteOptions(
            credentials: credentials,
            hostKeyValidator: { host, fingerprint in
                recorder.record(host: host, fingerprint: fingerprint)
                guard let trustedHost, trustedHost == host else { return true }
                return trustedFingerprint == fingerprint
            },
            progress: { progress in relay.send(progress) }
        )
    }
}
