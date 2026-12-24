//
//  RepositoryFormTests.swift
//  gitmonTests
//

import Foundation
import Testing
import GitKit
@testable import gitmon

/// What the form derives from the URL, and what it refuses.
@Suite("Repository form")
struct RepositoryFormTests {

    private let credentials = InMemoryCredentialStore()

    private func makeForm(_ url: String = "") -> RepositoryFormModel {
        let form = RepositoryFormModel(purpose: .add, credentials: credentials)
        form.remoteURL = url
        return form
    }

    /// Enters `text` one character at a time, like a user does.
    private func type(_ text: String, into form: RepositoryFormModel) {
        for end in text.indices { form.remoteURL = String(text[...end]) }
    }

    // MARK: - Suggestions

    @Test(arguments: [
        "ssh://git@example.com/home/git/base/repo.git",
        "ssh://git@example.com/~/base/repo.git",
        "git@example.com:base/repo.git",
    ])
    func typedAddressFillsNameAndUser(_ url: String) {
        let form = makeForm()
        type(url, into: form)
        #expect(form.name == "repo")
        #expect(form.username == "git")
        #expect(form.sshUserInURL == "git")
        #expect(form.authentication == .sshKey)
    }

    @Test func keepsNameTheUserTyped() {
        let form = makeForm("https://example.com/repo.git")
        form.name = "mine"
        form.remoteURL = "https://example.com/other.git"
        #expect(form.name == "mine")
    }

    @Test func httpsKeepsUsernameTheUserTyped() {
        let form = makeForm()
        form.username = "eve"
        form.remoteURL = "https://bob@example.com/repo.git"
        #expect(form.username == "eve")
    }

    /// The server would refuse any other user than the one in the URL.
    @Test func userInSSHAddressReplacesUsernameWhenEditing() {
        let old = RepositoryConfiguration(
            name: "repo", remoteURL: "https://example.com/repo.git", authentication: .password, username: "bob"
        )
        let form = RepositoryFormModel(purpose: .edit(old), credentials: credentials)
        type("ssh://git@example.com/repo.git", into: form)
        #expect(form.username == "git")
    }

    // MARK: - Password in the URL

    @Test func passwordMovesOutOfTheURL() {
        let form = makeForm("https://bob:to%40ken@example.com/repo.git")
        #expect(form.remoteURL == "https://bob@example.com/repo.git")
        #expect(form.password == "to@ken")
        #expect(form.username == "bob")
        #expect(form.authentication == .password)
    }

    @Test func refusesPasswordOverPlainHTTP() {
        let form = makeForm("http://example.com/repo.git")
        form.authentication = .password
        form.username = "bob"
        form.password = "token"
        #expect(form.validationMessage == L10n.tr("form.validation.insecure"))
        form.authentication = .none
        #expect(form.canSave)
    }

    // MARK: - Validation

    @Test(arguments: [
        ("", "form.validation.url"),
        ("not a url", "form.validation.url"),
        ("ssh://git@example.com:base/repo.git", "form.validation.url"),
        ("https://example.com", "form.validation.path"),
        ("ssh://git@example.com/", "form.validation.path"),
    ])
    func refusesUnusableURL(_ url: String, _ message: String) {
        let form = makeForm(url)
        form.name = "repo"
        #expect(form.validationMessage == L10n.tr(message))
        #expect(!form.canSave)
    }

    @Test func asksForWhatIsMissing() throws {
        let form = makeForm("https://example.com/repo.git")
        #expect(form.canSave) // public repository
        form.name = "  "
        #expect(form.validationMessage == L10n.tr("form.validation.name"))
        form.name = "repo"
        form.authentication = .password
        #expect(form.validationMessage == L10n.tr("form.validation.password"))
        form.password = "token"
        #expect(form.validationMessage == L10n.tr("form.validation.username"))
        form.username = "bob"
        #expect(form.canSave)

        form.remoteURL = "ssh://git@example.com/repo.git"
        form.authentication = .sshKey
        #expect(form.validationMessage == L10n.tr("form.validation.key"))
        try form.usePrivateKey(TestKeys.encrypted)
        #expect(form.validationMessage == L10n.tr("form.validation.passphrase"))
        form.savesPassphrase = false // asked for on every connection
        #expect(form.canSave)
    }

    // MARK: - Private keys

    @Test func acceptsDamagedKey() throws {
        let form = makeForm()
        try form.usePrivateKey(TestKeys.plain.replacingOccurrences(of: "\n", with: "  \r\n"))
        #expect(form.keyInfo?.isEncrypted == false)
        #expect(!form.privateKey.contains("\r"))
    }

    @Test func explainsUnusableKey() {
        let form = makeForm()
        #expect(throws: RepositoryFormModel.FormError.emptyClipboard) { try form.usePrivateKey(" \n") }
        #expect(throws: RepositoryFormModel.FormError.publicKeyInsteadOfPrivateKey) {
            try form.usePrivateKey(TestKeys.publicKey)
        }
        #expect(throws: RepositoryFormModel.FormError.invalidPrivateKey) { try form.usePrivateKey("hello") }
        #expect(throws: RepositoryFormModel.FormError.unreadableKeyFile) {
            try form.importPrivateKey(from: URL(filePath: "/does/not/exist"))
        }
        #expect(form.privateKey.isEmpty)
    }
}
