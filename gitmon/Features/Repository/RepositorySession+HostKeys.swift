//
//  RepositorySession+HostKeys.swift
//  gitmon
//
//  Trust on first use of SSH host keys.
//

import Foundation

extension RepositorySession {

    /// Trusts `hostKey` from now on, after the user confirmed that the server
    /// changed. Only the key that was shown: any other is still refused.
    func trustHostKey(_ hostKey: RepositoryConfiguration.TrustedHostKey) {
        do { try saveTrustedHostKey(hostKey) } catch { present(error) }
    }

    /// Remembers the host key seen during the operation when the host has no
    /// trusted key yet (trust on first use).
    /// - Throws: when the configuration could not be saved. The key is then
    ///   not remembered, and the next connection trusts whatever key it sees.
    func storeFirstSeenHostKey() throws {
        defer { hostKeyRecorder = nil }
        guard let seen = hostKeyRecorder?.seen else { return }
        if configuration.trustedHostKey?.host != seen.host {
            try saveTrustedHostKey(.init(host: seen.host, fingerprint: seen.fingerprint))
        }
    }

    private func saveTrustedHostKey(_ hostKey: RepositoryConfiguration.TrustedHostKey) throws {
        var changed = configuration
        changed.trustedHostKey = hostKey
        try store.upsert(changed)
    }
}
