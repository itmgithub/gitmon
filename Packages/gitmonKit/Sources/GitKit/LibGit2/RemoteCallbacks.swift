//
//  RemoteCallbacks.swift
//  GitKit
//
//  Bridges libgit2's C remote callbacks (credentials, host key check,
//  progress, push status) to Swift. libgit2 hands an opaque `payload`
//  pointer to every callback; we use it to carry a `RemoteCallbackContext`.
//

import Foundation
import Clibgit2

/// Per-operation state shared with the libgit2 callbacks.
///
/// Only accessed from the engine's serial queue (the thread that runs the
/// libgit2 operation), hence `@unchecked Sendable`.
final class RemoteCallbackContext: @unchecked Sendable {
    let options: GitRemoteOptions

    /// The configured URL of the remote. Credentials only go to this server.
    let remoteURL: String

    /// Number of times real credentials (not just a username) were handed
    /// out. libgit2 asks again when the server rejects them; we give up after
    /// the first rejection to avoid an endless loop.
    private var credentialAttempts = 0

    /// A Swift error raised inside a callback; preferred over the generic
    /// libgit2 error when the operation fails.
    var failure: GitError?

    /// References the remote refused to update during a push.
    var rejectedReferences: [(reference: String, reason: String)] = []

    /// - Throws: when ``checkEmbeddedPassword(in:)`` refuses the URL.
    init(options: GitRemoteOptions, remoteURL: String) throws(GitError) {
        try Self.checkEmbeddedPassword(in: remoteURL)
        self.options = options
        self.remoteURL = remoteURL
    }

    /// Wires the libgit2 remote callbacks to this context.
    ///
    /// The payload is an *unretained* pointer to `self`: the caller must keep
    /// the context alive (for example with `withExtendedLifetime`) for as long
    /// as libgit2 may invoke the callbacks.
    func install(into callbacks: inout git_remote_callbacks) {
        callbacks.payload = Unmanaged.passUnretained(self).toOpaque()
        callbacks.credentials = remoteCredentialsCallback
        callbacks.certificate_check = remoteCertificateCheckCallback
        callbacks.transfer_progress = remoteTransferProgressCallback
        callbacks.push_update_reference = remotePushUpdateReferenceCallback
    }

    /// Converts a failed libgit2 return code into the most specific error.
    func error(for code: Int32) -> GitError {
        failure ?? GitError.lastError(code: code)
    }

    // MARK: Credentials

    fileprivate func acquireCredential(
        _ out: UnsafeMutablePointer<UnsafeMutablePointer<git_credential>?>,
        url: String,
        usernameFromURL: String?,
        allowedTypes: UInt32
    ) -> Int32 {
        func allows(_ type: git_credential_t) -> Bool { allowedTypes & type.rawValue != 0 }

        if let refusal = refusal(toSendCredentialsTo: url) {
            failure = refusal
            return GIT_EUSER.rawValue
        }

        switch options.credentials {
        case .none:
            failure = .authenticationRequired
            return GIT_EUSER.rawValue

        case let .userPassword(username, password):
            let user = signInUser(configured: username, fromURL: usernameFromURL) ?? ""
            if allows(GIT_CREDENTIAL_USERNAME) && !allows(GIT_CREDENTIAL_USERPASS_PLAINTEXT) {
                return git_credential_username_new(out, user)
            }
            guard allows(GIT_CREDENTIAL_USERPASS_PLAINTEXT) else {
                failure = .unsupportedAuthentication
                return GIT_EUSER.rawValue
            }
            guard registerAttempt() else { return GIT_EUSER.rawValue }
            return git_credential_userpass_plaintext_new(out, user, password)

        case let .sshKey(username, privateKey, publicKey, passphrase):
            let user = signInUser(configured: username, fromURL: usernameFromURL) ?? "git"
            // SSH first asks for the user name when the URL does not contain one.
            if allows(GIT_CREDENTIAL_USERNAME) && !allows(GIT_CREDENTIAL_SSH_KEY) {
                return git_credential_username_new(out, user)
            }
            guard allows(GIT_CREDENTIAL_SSH_KEY) || allows(GIT_CREDENTIAL_SSH_MEMORY) else {
                failure = .unsupportedAuthentication
                return GIT_EUSER.rawValue
            }
            guard registerAttempt() else { return GIT_EUSER.rawValue }
            let phrase = (passphrase?.isEmpty ?? true) ? nil : passphrase
            // Repair formatting damage (whitespace, missing blank line…) first.
            let key = SSHKeyInspector.normalize(privateKey) ?? privateKey
            return git_credential_ssh_key_memory_new(out, user, publicKey, key, phrase)
        }
    }

    private func registerAttempt() -> Bool {
        credentialAttempts += 1
        if credentialAttempts > 1 {
            failure = .authenticationFailed
            return false
        }
        return true
    }

    // MARK: Host keys

    fileprivate func checkCertificate(_ cert: UnsafeMutablePointer<git_cert>, isValid: Bool, host: String) -> Int32 {
        guard cert.pointee.cert_type == GIT_CERT_HOSTKEY_LIBSSH2 else {
            // X.509 (HTTPS): trust the system's validation (SecureTransport).
            return isValid ? 0 : GIT_PASSTHROUGH.rawValue
        }
        guard let validator = options.hostKeyValidator else { return 0 }

        let fingerprint = cert.withMemoryRebound(to: git_cert_hostkey.self, capacity: 1) { hostKey -> String? in
            guard hostKey.pointee.type.rawValue & GIT_CERT_SSH_SHA256.rawValue != 0 else { return nil }
            var hash = hostKey.pointee.hash_sha256
            let data = withUnsafeBytes(of: &hash) { Data($0) }
            // OpenSSH notation: unpadded base64.
            let base64 = data.base64EncodedString().replacingOccurrences(of: "=", with: "")
            return "SHA256:\(base64)"
        }
        guard let fingerprint else {
            failure = .hostKeyRejected(host: host, fingerprint: "unknown")
            return GIT_ECERTIFICATE.rawValue
        }
        if validator(host, fingerprint) { return 0 }
        failure = .hostKeyRejected(host: host, fingerprint: fingerprint)
        return GIT_ECERTIFICATE.rawValue
    }

    // MARK: Progress & push status

    fileprivate func reportProgress(_ stats: git_indexer_progress) {
        options.progress?(GitTransferProgress(
            totalObjects: Int(stats.total_objects),
            receivedObjects: Int(stats.received_objects),
            indexedObjects: Int(stats.indexed_objects),
            receivedBytes: Int(stats.received_bytes)
        ))
    }

    fileprivate func pushUpdated(reference: String, status: String?) {
        if let status {
            rejectedReferences.append((reference, status))
        }
    }
}

// MARK: - C callbacks
//
// Swift closures that do not capture context can be used as C function
// pointers. Each callback resolves its context from the payload pointer.

private func context(_ payload: UnsafeMutableRawPointer?) -> RemoteCallbackContext? {
    payload.map { Unmanaged<RemoteCallbackContext>.fromOpaque($0).takeUnretainedValue() }
}

private let remoteCredentialsCallback: git_credential_acquire_cb = { out, url, usernameFromURL, allowedTypes, payload in
    guard let out, let context = context(payload) else { return GIT_EUSER.rawValue }
    return context.acquireCredential(
        out,
        url: url.map { String(cString: $0) } ?? "",
        usernameFromURL: usernameFromURL.map { String(cString: $0) },
        allowedTypes: allowedTypes
    )
}

private let remoteCertificateCheckCallback: git_transport_certificate_check_cb = { cert, valid, host, payload in
    guard let cert, let context = context(payload) else { return GIT_PASSTHROUGH.rawValue }
    return context.checkCertificate(cert, isValid: valid != 0, host: host.map { String(cString: $0) } ?? "")
}

private let remoteTransferProgressCallback: git_indexer_progress_cb = { stats, payload in
    guard let stats, let context = context(payload) else { return 0 }
    context.reportProgress(stats.pointee)
    return 0
}

private let remotePushUpdateReferenceCallback: git_push_update_reference_cb = { refname, status, payload in
    guard let context = context(payload) else { return 0 }
    context.pushUpdated(
        reference: refname.map { String(cString: $0) } ?? "",
        status: status.map { String(cString: $0) }
    )
    return 0
}
