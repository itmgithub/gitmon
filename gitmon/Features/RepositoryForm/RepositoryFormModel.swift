//
//  RepositoryFormModel.swift
//  gitmon
//

import Foundation
import Observation
import GitKit

/// Editing state and validation for creating or changing a repository.
@Observable
final class RepositoryFormModel {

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

    // MARK: Fields

    var name = "" {
        didSet { nameWasEdited = nameWasEdited || name != suggestedName }
    }
    var remoteURL = "" {
        didSet { remoteURLDidChange() }
    }
    var authentication: RepositoryConfiguration.AuthenticationMethod = .none
    var username = "" {
        didSet { usernameWasEdited = usernameWasEdited || username != suggestedUsername }
    }
    var password = ""
    var privateKey = ""
    var passphrase = ""
    /// Store the passphrase in the Keychain; otherwise it is asked for on
    /// every connection.
    var savesPassphrase = true
    var authorName = ""
    var authorEmail = ""

    // MARK: State

    let purpose: Purpose
    @ObservationIgnored private let original: RepositoryConfiguration?
    /// For a copy: the values it started with, to detect an unchanged copy.
    @ObservationIgnored private var copiedValues: Values?
    @ObservationIgnored private var nameWasEdited = false
    @ObservationIgnored private var suggestedName = ""
    @ObservationIgnored private var usernameWasEdited = false
    @ObservationIgnored private var suggestedUsername = ""

    init(purpose: Purpose, credentials: CredentialStoring) {
        self.purpose = purpose
        let configuration: RepositoryConfiguration
        switch purpose {
        case .add:
            original = nil
            return
        case let .edit(edited):
            original = edited
            configuration = edited
        case let .copy(source):
            original = nil
            configuration = source
        }
        name = configuration.name
        remoteURL = configuration.remoteURL
        authentication = configuration.authentication
        username = configuration.username
        authorName = configuration.authorName
        authorEmail = configuration.authorEmail
        password = (try? credentials.secret(.password, for: configuration.id)) ?? ""
        privateKey = (try? credentials.secret(.privateKey, for: configuration.id)) ?? ""
        passphrase = (try? credentials.secret(.passphrase, for: configuration.id)) ?? ""
        savesPassphrase = configuration.savesPassphrase
        nameWasEdited = true
        usernameWasEdited = true

        if case .copy = purpose {
            // Name and username of a copy follow a changed URL, unless they
            // differ from what the source's URL suggests.
            suggestedName = parsedURL?.repositoryName ?? ""
            nameWasEdited = name != suggestedName
            suggestedUsername = parsedURL?.user ?? ""
            usernameWasEdited = username != suggestedUsername
            copiedValues = values
        }
    }

    // MARK: Derived values

    var parsedURL: RemoteURL? { RemoteURL(remoteURL) }

    var transport: RemoteTransport? { parsedURL?.transport }

    var availableMethods: [RepositoryConfiguration.AuthenticationMethod] {
        transport.map { RepositoryConfiguration.AuthenticationMethod.available(for: $0) } ?? []
    }

    /// `true` for a copy that has not been changed (yet). Saving it would
    /// only create a duplicate.
    var isUnchangedCopy: Bool {
        copiedValues != nil && copiedValues == values
    }

    /// Information about the entered private key (nil if none or invalid).
    var keyInfo: SSHKeyInspector.KeyInfo? { SSHKeyInspector.inspect(privateKey) }

    /// The first problem that prevents saving, as localized text.
    var validationMessage: String? {
        guard parsedURL != nil else { return L10n.tr("form.validation.url") }
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return L10n.tr("form.validation.name") }
        switch authentication {
        case .none:
            return nil
        case .password:
            if password.isEmpty { return L10n.tr("form.validation.password") }
            if transport == .https && username.isEmpty { return L10n.tr("form.validation.username") }
        case .sshKey:
            guard let keyInfo else { return L10n.tr("form.validation.key") }
            if keyInfo.isEncrypted && savesPassphrase && passphrase.isEmpty {
                return L10n.tr("form.validation.passphrase")
            }
        }
        return nil
    }

    var canSave: Bool { validationMessage == nil }

    // MARK: Actions

    /// Reads a private key from a file picked in the document picker.
    func importPrivateKey(from url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
            throw FormError.unreadableKeyFile
        }
        try usePrivateKey(text)
    }

    /// Accepts a pasted or imported key after validating it.
    ///
    /// The key is stored in normalised form: copy & paste from mail, notes or
    /// web pages often adds trailing spaces, Windows line endings or removes
    /// the blank line after PEM headers, which OpenSSL would reject.
    func usePrivateKey(_ text: String?) throws {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw FormError.emptyClipboard
        }
        guard let normalized = SSHKeyInspector.normalize(text) else {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("ssh-") || trimmed.hasPrefix("ecdsa-") || trimmed.contains("PUBLIC KEY") {
                throw FormError.publicKeyInsteadOfPrivateKey
            }
            throw FormError.invalidPrivateKey
        }
        privateKey = normalized
    }

    /// Validates and stores the configuration and its secrets.
    /// - Throws: ``FormError/unchangedCopy`` for a copy without changes.
    @discardableResult
    func save(to store: RepositoryStore, credentials: CredentialStoring) throws -> RepositoryConfiguration {
        if isUnchangedCopy { throw FormError.unchangedCopy }
        let url = remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
        var configuration = original ?? RepositoryConfiguration(name: name, remoteURL: url, authentication: authentication)
        if case let .copy(source) = purpose {
            // Same server, same host key; cleared below when the host differs.
            configuration.trustedHostKey = source.trustedHostKey
        }
        // A different server means a different host key.
        if configuration.host != parsedURL?.host {
            configuration.trustedHostKey = nil
        }
        configuration.name = name.trimmingCharacters(in: .whitespaces)
        configuration.remoteURL = url
        configuration.authentication = authentication
        configuration.username = authentication == .none ? "" : username.trimmingCharacters(in: .whitespaces)
        configuration.authorName = authorName.trimmingCharacters(in: .whitespaces)
        configuration.authorEmail = authorEmail.trimmingCharacters(in: .whitespaces)

        let id = configuration.id
        try credentials.setSecret(authentication == .password ? password : nil, kind: .password, for: id)
        try credentials.setSecret(authentication == .sshKey ? privateKey : nil, kind: .privateKey, for: id)
        configuration.savesPassphrase = savesPassphrase
        let storedPassphrase = authentication == .sshKey && savesPassphrase ? passphrase : nil
        try credentials.setSecret(storedPassphrase, kind: .passphrase, for: id)
        try store.upsert(configuration)
        return configuration
    }

    // MARK: Private

    /// The values that end up in the configuration and the Keychain, in the
    /// form ``save(to:credentials:)`` stores them.
    private struct Values: Equatable {
        var name, remoteURL, username, authorName, authorEmail: String
        var authentication: RepositoryConfiguration.AuthenticationMethod
        var password, privateKey, passphrase: String
        var savesPassphrase: Bool
    }

    private var values: Values {
        Values(
            name: name.trimmingCharacters(in: .whitespaces),
            remoteURL: remoteURL.trimmingCharacters(in: .whitespacesAndNewlines),
            username: authentication == .none ? "" : username.trimmingCharacters(in: .whitespaces),
            authorName: authorName.trimmingCharacters(in: .whitespaces),
            authorEmail: authorEmail.trimmingCharacters(in: .whitespaces),
            authentication: authentication,
            password: authentication == .password ? password : "",
            privateKey: authentication == .sshKey ? privateKey : "",
            passphrase: authentication == .sshKey && savesPassphrase ? passphrase : "",
            savesPassphrase: savesPassphrase
        )
    }

    private func remoteURLDidChange() {
        guard let parsedURL else { return }
        // Suggest a name from the URL until the user typed one.
        suggestedName = parsedURL.repositoryName
        if !nameWasEdited {
            name = suggestedName
        }
        // Likewise the user embedded in the URL (`git` in `ssh://git@host/…`).
        suggestedUsername = parsedURL.user ?? ""
        if !usernameWasEdited {
            username = suggestedUsername
        }
        if !availableMethods.contains(authentication), let first = availableMethods.first {
            authentication = first
        }
    }
}
