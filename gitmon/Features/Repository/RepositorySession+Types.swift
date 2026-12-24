//
//  RepositorySession+Types.swift
//  gitmon
//

import Foundation

extension RepositorySession {

    /// The git operation that is currently running.
    enum Operation: Equatable {
        case cloning, fetching, pulling, pushing, committing, staging, switching
    }

    /// An error shown to the user.
    struct AlertContent: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        /// The changed SSH host key named in the message, which the user can
        /// choose to trust.
        var rejectedHostKey: RepositoryConfiguration.TrustedHostKey?
    }

    /// A request to enter the passphrase of the SSH key.
    struct PassphraseRequest: Identifiable {
        let id = UUID()
        /// The previous attempt failed (wrong passphrase).
        var isRetry = false
    }
}

/// Errors raised by the session itself (not by git).
enum SessionError: Error {
    case missingPrivateKey
}
