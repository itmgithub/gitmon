//
//  RepositoryFormSavingTests.swift
//  gitmonTests
//

import Foundation
import Testing
@testable import gitmon

/// What ends up in the list and in the Keychain when the form is saved.
@Suite("Saving the repository form")
struct RepositoryFormSavingTests {

    private let app = TestApp()

    private func save(_ form: RepositoryFormModel) throws -> RepositoryConfiguration {
        try form.save(to: app.store, credentials: app.credentials)
    }

    /// A saved SSH repository with a trusted host key.
    private func savedSSHRepository() throws -> RepositoryConfiguration {
        let form = RepositoryFormModel(purpose: .add, credentials: app.credentials)
        form.remoteURL = "ssh://git@example.com/repo.git"
        form.privateKey = TestKeys.encrypted
        form.passphrase = "secret"
        var saved = try save(form)
        saved.trustedHostKey = .init(host: "example.com", fingerprint: "SHA256:abc")
        try app.store.upsert(saved)
        return saved
    }

    @Test func secretsGoToTheKeychainOnly() throws {
        let form = RepositoryFormModel(purpose: .add, credentials: app.credentials)
        form.remoteURL = " https://bob:token@example.com/repo.git "
        let saved = try save(form)
        #expect(app.store.repositories == [saved])
        #expect(saved.remoteURL == "https://bob@example.com/repo.git")
        #expect(try app.credentials.secret(.password, for: saved.id) == "token")
        let json = try JSONEncoder().encode(app.store.repositories)
        #expect(!String(decoding: json, as: UTF8.self).contains("token"))
    }

    @Test func passphraseIsOnlyStoredWhenAsked() throws {
        let saved = try savedSSHRepository()
        #expect(try app.credentials.secret(.passphrase, for: saved.id) == "secret")
        let form = RepositoryFormModel(purpose: .edit(saved), credentials: app.credentials)
        form.savesPassphrase = false
        _ = try save(form)
        #expect(try app.credentials.secret(.passphrase, for: saved.id) == nil)
        #expect(try app.credentials.secret(.privateKey, for: saved.id) != nil)
    }

    @Test func otherMethodRemovesOldSecrets() throws {
        let saved = try savedSSHRepository()
        let form = RepositoryFormModel(purpose: .edit(saved), credentials: app.credentials)
        form.authentication = .password
        form.password = "pw"
        let changed = try save(form)
        #expect(changed.id == saved.id)
        #expect(app.store.repositories.count == 1)
        #expect(try app.credentials.secret(.privateKey, for: saved.id) == nil)
        #expect(try app.credentials.secret(.passphrase, for: saved.id) == nil)
        #expect(try app.credentials.secret(.password, for: saved.id) == "pw")
    }

    @Test func otherServerForgetsTheHostKey() throws {
        let saved = try savedSSHRepository()
        let form = RepositoryFormModel(purpose: .edit(saved), credentials: app.credentials)
        form.remoteURL = "ssh://git@example.com/other.git"
        #expect(try save(form).trustedHostKey == saved.trustedHostKey)
        form.remoteURL = "ssh://git@example.org/other.git"
        #expect(try save(form).trustedHostKey == nil)
    }

    // MARK: - Copies

    @Test func copyIsANewRepositoryWithTheSameSecrets() throws {
        let source = try savedSSHRepository()
        let form = RepositoryFormModel(purpose: .copy(of: source), credentials: app.credentials)
        form.remoteURL = "ssh://git@example.com/second.git"
        let copy = try save(form)
        #expect(copy.id != source.id)
        #expect(copy.name == "second")
        #expect(copy.trustedHostKey == source.trustedHostKey)
        #expect(try app.credentials.secret(.privateKey, for: copy.id) == TestKeys.encrypted)
        #expect(app.store.repository(with: source.id) == source)
    }

    @Test func unchangedCopyIsRefused() throws {
        let source = try savedSSHRepository()
        let form = RepositoryFormModel(purpose: .copy(of: source), credentials: app.credentials)
        #expect(form.isUnchangedCopy)
        #expect(throws: RepositoryFormModel.FormError.unchangedCopy) { try save(form) }
        #expect(app.store.repositories.count == 1)
    }
}
