//
//  RepositoryFormModel+Types.swift
//  gitmon
//

import Foundation

extension RepositoryFormModel {

    /// Problems with a private key the user imports or pastes. Turned into
    /// text by ``ErrorPresentation``.
    enum FormError: Error {
        case unreadableKeyFile
        case emptyClipboard
        case invalidPrivateKey
        /// A public key (`ssh-ed25519 AAAA…`, `.pub` file) instead of the private key.
        case publicKeyInsteadOfPrivateKey
        /// A copy that is identical to the repository it was copied from.
        case unchangedCopy
    }

    /// What the form does with the configuration it starts from.
    enum Purpose {
        /// A new, empty configuration.
        case add
        /// Changes an existing configuration.
        case edit(RepositoryConfiguration)
        /// A new configuration that starts as a copy of an existing one,
        /// secrets included, for example for another repository on the same
        /// server.
        case copy(of: RepositoryConfiguration)
    }
}
