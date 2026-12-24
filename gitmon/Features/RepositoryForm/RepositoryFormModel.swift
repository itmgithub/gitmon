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
        // Only when it could not be moved to the Keychain at startup.
        if password.isEmpty, let embedded = RemoteURL(configuration.remoteURL)?.password { password = embedded }
        nameWasEdited = true
        usernameWasEdited = true
        if let user = sshUserInURL { username = user }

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

    /// The user in an SSH URL (`git` in `ssh://git@host/…`). It decides who
    /// signs in, so the username field shows it and cannot differ from it.
    var sshUserInURL: String? { transport == .ssh ? parsedURL?.user : nil }

    var availableMethods: [RepositoryConfiguration.AuthenticationMethod] {
        transport.map { RepositoryConfiguration.AuthenticationMethod.available(for: $0) } ?? []
    }

    /// `true` for a copy that has not been changed (yet). Saving it would
    /// only create a duplicate.
    var isUnchangedCopy: Bool {
        copiedValues != nil && copiedValues == values
    }

    // MARK: Actions

    /// Validates and stores the configuration and its secrets.
    /// - Throws: ``FormError/unchangedCopy`` for a copy without changes.
    @discardableResult
    func save(to store: RepositoryStore, credentials: CredentialStoring) throws -> RepositoryConfiguration {
        if isUnchangedCopy { throw FormError.unchangedCopy }
        let url = RemoteURL.removingPassword(from: remoteURL.trimmingCharacters(in: .whitespacesAndNewlines))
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
        if let embedded = parsedURL.password {
            // The URL is stored as plain text: move the password to its own
            // field, which ends up in the Keychain.
            password = embedded
            authentication = .password
            if username.isEmpty { username = parsedURL.user ?? "" }
            remoteURL = RemoteURL.removingPassword(from: remoteURL) // calls this method again
            return
        }
        // Suggest a name from the URL until the user typed one.
        suggestedName = parsedURL.repositoryName
        if !nameWasEdited {
            name = suggestedName
        }
        // Likewise the user embedded in the URL (`git` in `ssh://git@host/…`).
        suggestedUsername = parsedURL.user ?? ""
        if !usernameWasEdited || sshUserInURL != nil {
            username = suggestedUsername
        }
        if !availableMethods.contains(authentication), let first = availableMethods.first {
            authentication = first
        }
    }
}
