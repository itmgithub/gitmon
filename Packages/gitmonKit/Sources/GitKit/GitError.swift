//
//  GitError.swift
//  GitKit
//

import Foundation

/// Errors thrown by a ``GitEngine``.
///
/// The cases describe *what* went wrong; turning them into (localized) user
/// facing text is up to the presentation layer.
public enum GitError: Error, Sendable, Equatable {
    /// The directory is not a git repository (or does not exist).
    case notARepository
    /// The remote requires credentials but none were configured.
    case authenticationRequired
    /// The configured credentials were rejected by the remote.
    case authenticationFailed
    /// The remote does not offer an authentication method that matches the
    /// configured credentials (for example only keys while a password is set).
    case unsupportedAuthentication
    /// The SSH private key could not be read: wrong passphrase, or a key
    /// format the SSH library does not support. `detail` is the original
    /// (English) libssh2 message, useful for support.
    case invalidPrivateKey(detail: String)
    /// The SSH host key was not accepted by the ``GitHostKeyValidator``.
    case hostKeyRejected(host: String, fingerprint: String)
    /// A password was not sent, because the connection to `host` is not
    /// encrypted (`http://`).
    case insecureConnection(host: String)
    /// The remote redirected to `host`, another server than the configured
    /// one. The credentials were not sent there.
    case redirectedToOtherServer(host: String)
    /// There are no staged changes.
    case nothingToCommit
    /// Git does not allow this name for a branch.
    case invalidBranchName(String)
    /// There already is a branch with this name, here or on the server.
    case branchExists(String)
    /// A merge has to be finished (committed) first.
    case mergeInProgress
    /// The operation needs a branch, but HEAD is detached.
    case detachedHead
    /// The repository has no `origin` remote.
    case noRemote
    /// A merge left conflicts in the given paths. The repository stays in the
    /// merging state until the conflicts are resolved, staged and committed.
    case mergeConflicts(paths: [String])
    /// Local changes would be overwritten by pulled changes or by the files
    /// of another branch.
    case localChangesWouldBeOverwritten
    /// The remote refused to update a reference (for example non fast-forward).
    case pushRejected(reference: String, reason: String)
    /// The remote could not be reached or answered with an error.
    /// `detail` is the original (English) message, useful for support.
    case network(NetworkFailure, detail: String)
    /// Any other libgit2 error.
    case libgit2(code: Int32, message: String)
}

/// Why talking to a remote failed.
public enum NetworkFailure: Sendable, Equatable {
    /// The host name could not be resolved (typo, or no DNS / internet).
    case hostNotFound
    /// The server refused the connection (wrong port, service down).
    case connectionRefused
    case timedOut
    /// The device has no network connection.
    case offline
    /// The TLS certificate of the server is not trusted (expired,
    /// self-signed, wrong host).
    case untrustedCertificate
    /// The server answered with an unexpected HTTP status, e.g. 404 or 500.
    case httpStatus(Int)
    /// The SSH server has no repository at the path in the URL. (Over HTTPS
    /// this is ``httpStatus(_:)`` with 404.)
    case repositoryNotFound
    /// Any other transport level failure (SSH handshake, broken connection…).
    case other

    /// Classifies a libgit2 / libssh2 error message; nil when the message is
    /// not about the network.
    static func classify(message: String, isTransportError: Bool) -> NetworkFailure? {
        let text = message.lowercased()
        if text.contains("failed to resolve address") { return .hostNotFound }
        if text.contains("connection refused") { return .connectionRefused }
        if text.contains("timed out") { return .timedOut }
        if text.contains("network is unreachable") || text.contains("not connected to the internet")
            || text.contains("network is down") {
            return .offline
        }
        if text.contains("untrusted connection") || text.contains("certificate") { return .untrustedCertificate }
        if let range = text.range(of: "unexpected http status code: "),
           let status = Int(text[range.upperBound...].prefix(while: \.isNumber)) {
            return .httpStatus(status)
        }
        // Sent by git itself, and by hosting services such as GitHub.
        if text.contains("does not appear to be a git repository") || text.contains("repository not found") {
            return .repositoryNotFound
        }
        return isTransportError ? .other : nil
    }
}

extension GitError: CustomStringConvertible {
    /// Developer oriented (English) description, mainly for logging and tests.
    public var description: String {
        switch self {
        case .notARepository: "Not a git repository"
        case .authenticationRequired: "Authentication required"
        case .authenticationFailed: "Authentication failed"
        case .unsupportedAuthentication: "Authentication method not supported by the remote"
        case let .invalidPrivateKey(detail): "Private key unreadable or wrong passphrase: \(detail)"
        case let .hostKeyRejected(host, fingerprint): "Host key of \(host) rejected (\(fingerprint))"
        case let .insecureConnection(host): "Password not sent to \(host): connection is not encrypted"
        case let .redirectedToOtherServer(host): "Credentials not sent to other server \(host)"
        case .nothingToCommit: "Nothing to commit"
        case let .invalidBranchName(name): "Invalid branch name \(name)"
        case let .branchExists(name): "Branch \(name) already exists"
        case .mergeInProgress: "A merge is in progress"
        case .detachedHead: "HEAD is detached"
        case .noRemote: "No remote named origin"
        case let .mergeConflicts(paths): "Merge conflicts in \(paths.joined(separator: ", "))"
        case .localChangesWouldBeOverwritten: "Local changes would be overwritten"
        case let .pushRejected(reference, reason): "Push of \(reference) rejected: \(reason)"
        case let .network(failure, detail): "Network error \(failure): \(detail)"
        case let .libgit2(code, message): "libgit2 error \(code): \(message)"
        }
    }
}
