//
//  EmbeddedPasswordTests.swift
//  gitmonTests
//

import Foundation
import Testing
@testable import gitmon

/// Moving passwords that v1.0 left in URLs to the Keychain.
@Suite("Passwords in saved URLs")
struct EmbeddedPasswordTests {

    private static let unsafeURL = "https://bob:token@example.com/repo.git"
    private static let safeURL = "https://bob@example.com/repo.git"

    @Test func movesPasswordOutOfListAndClone() async throws {
        let repository = RepositoryConfiguration.https(Self.unsafeURL)
        let app = TestApp([repository])
        try app.makeWorkingCopy(of: repository)
        app.engine.with { $0.originURL = Self.unsafeURL }

        await app.dependencies.secureEmbeddedPasswords()

        let secured = try #require(app.store.repository(with: repository.id))
        #expect(secured.remoteURL == Self.safeURL)
        #expect(secured.username == "bob")
        #expect(secured.authentication == .password)
        #expect(try app.credentials.secret(.password, for: repository.id) == "token")
        #expect(app.engine.with { $0.originURL } == Self.safeURL)
    }

    @Test func keepsPasswordTheUserEntered() async throws {
        var repository = RepositoryConfiguration.https(Self.unsafeURL)
        repository.authentication = .password
        repository.username = "eve"
        let app = TestApp([repository])
        try app.credentials.setSecret("typed", kind: .password, for: repository.id)
        await app.dependencies.secureEmbeddedPasswords()
        #expect(try app.credentials.secret(.password, for: repository.id) == "typed")
        #expect(app.store.repository(with: repository.id)?.username == "eve")
        #expect(app.store.repository(with: repository.id)?.remoteURL == Self.safeURL)
    }

    /// Removing the password from the URL now would lose it.
    @Test func leavesURLAloneWhenTheKeychainFails() async throws {
        let repository = RepositoryConfiguration.https(Self.unsafeURL)
        let app = TestApp([repository], credentials: LockedCredentialStore())
        try app.makeWorkingCopy(of: repository)
        app.engine.with { $0.originURL = Self.unsafeURL }
        await app.dependencies.secureEmbeddedPasswords()
        #expect(app.store.repositories == [repository])
        #expect(app.engine.with { $0.originURL } == Self.unsafeURL)
    }

    @Test func ignoresCloneOfAnotherServer() async throws {
        let repository = RepositoryConfiguration.https()
        let app = TestApp([repository])
        try app.makeWorkingCopy(of: repository)
        let other = "https://bob:token@other.example/repo.git"
        app.engine.with { $0.originURL = other }
        await app.dependencies.secureEmbeddedPasswords()
        #expect(app.engine.with { $0.originURL } == other)
        #expect(app.store.repositories == [repository])
        #expect(try app.credentials.secret(.password, for: repository.id) == nil)
    }
}

/// A Keychain that cannot be used, for example because the device is locked.
private struct LockedCredentialStore: CredentialStoring {
    private let error = KeychainError(status: -25308) // errSecInteractionNotAllowed

    func secret(_ kind: SecretKind, for repositoryID: UUID) throws -> String? { throw error }
    func setSecret(_ value: String?, kind: SecretKind, for repositoryID: UUID) throws { throw error }
    func removeAllSecrets(for repositoryID: UUID) throws { throw error }
}
