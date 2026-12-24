//
//  SSHConnectionTests.swift
//  gitmonTests
//

import Foundation
import Testing
import GitKit
@testable import gitmon

/// Trusting host keys, and the key and passphrase used to sign in.
@Suite("SSH connections")
struct SSHConnectionTests {

    private static let firstKey = RepositoryConfiguration.TrustedHostKey(host: "example.com", fingerprint: "SHA256:first")
    private static let otherKey = RepositoryConfiguration.TrustedHostKey(host: "example.com", fingerprint: "SHA256:other")

    /// A cloned SSH repository of which the key is in the Keychain.
    private func makeApp(
        _ repository: RepositoryConfiguration, key: String = TestKeys.plain
    ) throws -> (app: TestApp, session: RepositorySession) {
        let app = TestApp([repository])
        try app.makeWorkingCopy(of: repository)
        try app.credentials.setSecret(key, kind: .privateKey, for: repository.id)
        return (app, app.dependencies.session(for: repository))
    }

    private func present(_ key: RepositoryConfiguration.TrustedHostKey, on engine: FakeGitEngine) {
        engine.with { $0.hostKey = (key.host, key.fingerprint) }
    }

    // MARK: - Host keys

    @Test func remembersTheFirstHostKey() async throws {
        let repository = RepositoryConfiguration.ssh()
        let (app, session) = try makeApp(repository)
        present(Self.firstKey, on: app.engine)
        await session.pull()
        #expect(session.alert == nil)
        #expect(app.store.repository(with: repository.id)?.trustedHostKey == Self.firstKey)
    }

    @Test func changedHostKeyIsRefusedUntilTrusted() async throws {
        var repository = RepositoryConfiguration.ssh()
        repository.trustedHostKey = Self.firstKey
        let (app, session) = try makeApp(repository)
        present(Self.otherKey, on: app.engine)

        await session.push()
        #expect(session.alert?.rejectedHostKey == Self.otherKey)
        #expect(app.store.repository(with: repository.id)?.trustedHostKey == Self.firstKey)

        session.alert = nil
        session.trustHostKey(Self.otherKey)
        await session.push()
        #expect(session.alert == nil)

        // Only the key that was shown is trusted.
        present(Self.firstKey, on: app.engine)
        await session.push()
        #expect(session.alert?.rejectedHostKey == Self.firstKey)
    }

    /// Without a fingerprint there is nothing the user could compare.
    @Test func unknownHostKeyCannotBeTrusted() {
        let error = GitError.hostKeyRejected(host: "example.com", fingerprint: "unknown")
        #expect(ErrorPresentation(error).rejectedHostKey == nil)
    }

    // MARK: - Passphrase

    private func usedPassphrase(_ app: TestApp) -> String? {
        guard case let .sshKey(_, _, _, passphrase) = app.engine.with({ $0.options })?.credentials else { return nil }
        return passphrase
    }

    @Test func usesStoredPassphrase() async throws {
        let repository = RepositoryConfiguration.ssh()
        let (app, session) = try makeApp(repository, key: TestKeys.encrypted)
        try app.credentials.setSecret("secret", kind: .passphrase, for: repository.id)
        await session.pull()
        #expect(session.passphraseRequest == nil)
        #expect(usedPassphrase(app) == "secret")
    }

    @Test func asksForPassphraseAgainAfterAWrongOne() async throws {
        let (app, session) = try makeApp(.ssh(savesPassphrase: false), key: TestKeys.encrypted)
        app.engine.with { $0.failure = .invalidPrivateKey(detail: "") }
        let first = Task { await session.pull() }
        try #require(await eventually { session.passphraseRequest != nil })
        #expect(session.passphraseRequest?.isRetry == false)
        session.providePassphrase("wrong")
        await first.value

        app.engine.with { $0.failure = nil }
        let second = Task { await session.pull() }
        try #require(await eventually { session.passphraseRequest != nil })
        #expect(session.passphraseRequest?.isRetry == true)
        session.providePassphrase("secret")
        await second.value
        #expect(usedPassphrase(app) == "secret")
        // Entered, not saved.
        #expect(try app.credentials.secret(.passphrase, for: session.repositoryID) == nil)
    }

    @Test func cancellingThePassphraseConnectsToNothing() async throws {
        let (app, session) = try makeApp(.ssh(savesPassphrase: false), key: TestKeys.encrypted)
        let pull = Task { await session.pull() }
        try #require(await eventually { session.passphraseRequest != nil })
        session.cancelPassphraseRequest()
        await pull.value
        #expect(app.engine.calls.isEmpty)
        #expect(session.alert == nil)
        #expect(!session.isBusy)
    }

    @Test func plainKeyNeedsNoPassphrase() async throws {
        let (app, session) = try makeApp(.ssh(savesPassphrase: false))
        await session.pull()
        #expect(app.engine.calls == ["pull"])
        #expect(usedPassphrase(app) == nil)
    }

    @Test func missingKeyIsExplained() async {
        let repository = RepositoryConfiguration.ssh()
        let app = TestApp([repository])
        let session = app.dependencies.session(for: repository)
        await session.push()
        #expect(app.engine.calls.isEmpty)
        #expect(session.alert?.message == L10n.tr("error.missingPrivateKey"))
    }
}
