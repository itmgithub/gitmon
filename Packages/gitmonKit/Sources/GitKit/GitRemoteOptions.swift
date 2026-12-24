//
//  GitRemoteOptions.swift
//  GitKit
//
//  What an operation that talks to a remote needs: credentials, the host key
//  check and progress reporting.
//

import Foundation

/// Credentials used to authenticate against a remote.
///
/// Secrets are only kept in memory for the duration of an operation; storing
/// them securely is the responsibility of the caller (the app uses the
/// Keychain).
public enum GitCredentials: Sendable, Equatable {
    /// Anonymous access (public HTTPS repositories).
    case none
    /// Username/password (or token) authentication. Works for HTTPS and for
    /// SSH servers that allow password authentication.
    case userPassword(username: String, password: String)
    /// SSH public key authentication with an in-memory private key.
    ///
    /// - Parameters:
    ///   - username: The SSH user (usually `git`). When empty, the user from
    ///     the remote URL is used.
    ///   - privateKey: The private key in PEM or OpenSSH format.
    ///   - publicKey: Optional public key; derived from the private key when nil.
    ///   - passphrase: Passphrase of an encrypted private key.
    case sshKey(username: String, privateKey: String, publicKey: String?, passphrase: String?)
}

/// Decides whether an SSH host key is trusted.
///
/// - Parameters:
///   - host: The host name of the server.
///   - fingerprint: The SHA-256 fingerprint in OpenSSH notation (`SHA256:…`).
/// - Returns: `true` to continue connecting, `false` to abort.
public typealias GitHostKeyValidator = @Sendable (_ host: String, _ fingerprint: String) -> Bool

/// Progress of a network transfer (clone, fetch).
public struct GitTransferProgress: Sendable, Equatable {
    public var totalObjects: Int
    public var receivedObjects: Int
    public var indexedObjects: Int
    public var receivedBytes: Int

    public init(totalObjects: Int, receivedObjects: Int, indexedObjects: Int, receivedBytes: Int) {
        self.totalObjects = totalObjects
        self.receivedObjects = receivedObjects
        self.indexedObjects = indexedObjects
        self.receivedBytes = receivedBytes
    }

    /// Overall progress between 0 and 1 (receiving and indexing weigh equally).
    public var fractionCompleted: Double {
        guard totalObjects > 0 else { return 0 }
        return Double(receivedObjects + indexedObjects) / Double(totalObjects * 2)
    }
}

/// Options for operations that talk to a remote.
public struct GitRemoteOptions: Sendable {
    public var credentials: GitCredentials
    /// Validates SSH host keys. When nil every host key is accepted.
    public var hostKeyValidator: GitHostKeyValidator?
    /// Receives transfer progress. Called on a background queue.
    public var progress: (@Sendable (GitTransferProgress) -> Void)?

    public init(
        credentials: GitCredentials = .none,
        hostKeyValidator: GitHostKeyValidator? = nil,
        progress: (@Sendable (GitTransferProgress) -> Void)? = nil
    ) {
        self.credentials = credentials
        self.hostKeyValidator = hostKeyValidator
        self.progress = progress
    }
}
