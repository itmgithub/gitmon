//
//  RepositoryConfiguration.swift
//  gitmon
//

import Foundation
import GitKit

/// The configuration of one repository, as entered by the user.
///
/// Secrets (password, private key, passphrase) are *not* part of this type;
/// they are stored in the Keychain by a `CredentialStoring` implementation and
/// referenced by the repository `id`.
struct RepositoryConfiguration: Codable, Identifiable, Hashable {

    /// How to authenticate against the remote.
    enum AuthenticationMethod: String, Codable, CaseIterable, Identifiable {
        /// No credentials (public HTTPS repositories).
        case none
        /// Username + password (or access token); HTTPS and SSH.
        case password
        /// SSH private key with optional passphrase.
        case sshKey

        var id: String { rawValue }

        /// Methods that make sense for a transport.
        static func available(for transport: RemoteTransport) -> [AuthenticationMethod] {
            switch transport {
            case .https: [.none, .password]
            case .ssh: [.sshKey, .password]
            }
        }
    }

    /// SSH host key accepted on first connection (trust on first use).
    struct TrustedHostKey: Codable, Hashable {
        var host: String
        var fingerprint: String
    }

    var id: UUID
    var name: String
    var remoteURL: String
    var authentication: AuthenticationMethod
    /// User name for password or SSH authentication.
    var username: String
    /// Author of commits made in the app.
    var authorName: String
    var authorEmail: String
    var trustedHostKey: TrustedHostKey?
    /// Whether the passphrase of the SSH key is stored in the Keychain. When
    /// `false`, the user is asked for it each time a connection is made.
    var savesPassphrase: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(), name: String, remoteURL: String, authentication: AuthenticationMethod,
        username: String = "", authorName: String = "", authorEmail: String = "",
        trustedHostKey: TrustedHostKey? = nil, savesPassphrase: Bool = true, createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.remoteURL = remoteURL
        self.authentication = authentication
        self.username = username
        self.authorName = authorName
        self.authorEmail = authorEmail
        self.trustedHostKey = trustedHostKey
        self.savesPassphrase = savesPassphrase
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, remoteURL, authentication, username, authorName, authorEmail
        case trustedHostKey, savesPassphrase, createdAt
    }

    /// Decodes configurations written by older versions as well: those did
    /// not have `savesPassphrase` and always stored the passphrase.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        remoteURL = try container.decode(String.self, forKey: .remoteURL)
        authentication = try container.decode(AuthenticationMethod.self, forKey: .authentication)
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        authorName = try container.decodeIfPresent(String.self, forKey: .authorName) ?? ""
        authorEmail = try container.decodeIfPresent(String.self, forKey: .authorEmail) ?? ""
        trustedHostKey = try container.decodeIfPresent(TrustedHostKey.self, forKey: .trustedHostKey)
        savesPassphrase = try container.decodeIfPresent(Bool.self, forKey: .savesPassphrase) ?? true
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
    }

    /// Transport derived from the remote URL.
    var transport: RemoteTransport? { RemoteURL(remoteURL)?.transport }

    /// Host derived from the remote URL.
    var host: String? { RemoteURL(remoteURL)?.host }

    /// Signature used for commits; falls back to placeholder values so that a
    /// commit never fails because of a missing identity.
    var signature: GitSignature {
        GitSignature(
            name: authorName.isEmpty ? "GITmon" : authorName,
            email: authorEmail.isEmpty ? "gitmon@localhost" : authorEmail
        )
    }
}
