//
//  RemoteCallbackContext+Safety.swift
//  GitKit
//

import Foundation

extension RemoteCallbackContext {

    /// Refuses a URL that contains a password and is not encrypted: libgit2
    /// sends such a password itself, without asking `acquireCredential`.
    static func checkEmbeddedPassword(in remoteURL: String) throws(GitError) {
        if let url = RemoteURL(remoteURL), url.isPlainHTTP, url.password != nil {
            throw .insecureConnection(host: url.host)
        }
    }

    /// The user to sign in as; nil when neither names one.
    ///
    /// Over SSH the user in the URL wins: libgit2 has already announced that
    /// user to the server and refuses credentials for any other.
    func signInUser(configured: String, fromURL: String?) -> String? {
        if RemoteURL(remoteURL)?.transport != .https, let fromURL, !fromURL.isEmpty { return fromURL }
        return configured.isEmpty ? fromURL : configured
    }

    /// Why the configured credentials must not be sent to `url`, or nil when
    /// they may. `url` differs from ``remoteURL`` after an HTTP redirect.
    func refusal(toSendCredentialsTo url: String) -> GitError? {
        if case .none = options.credentials { return nil } // nothing to protect
        guard let target = RemoteURL(url) else {
            // Notations RemoteURL does not know are fine without a redirect.
            return url == remoteURL ? nil : .redirectedToOtherServer(host: url)
        }
        if url != remoteURL, RemoteURL(remoteURL)?.isSameServer(as: target) != true {
            return .redirectedToOtherServer(host: target.host)
        }
        return target.isPlainHTTP ? .insecureConnection(host: target.host) : nil
    }
}
