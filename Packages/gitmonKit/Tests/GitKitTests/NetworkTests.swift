//
//  NetworkTests.swift
//  GitKitTests
//
//  Tests against github.com. They need network access and are therefore only
//  enabled when the environment variable GITKIT_NETWORK_TESTS is set:
//
//    TEST_RUNNER_GITKIT_NETWORK_TESTS=1 xcodebuild test -scheme gitmonKit-Package \
//      -destination 'platform=iOS Simulator,name=iPhone 17'
//

import Foundation
import Testing
@testable import GitKit

@Suite(
    "Network",
    .enabled(if: ProcessInfo.processInfo.environment["GITKIT_NETWORK_TESTS"] != nil)
)
struct NetworkTests {

    let engine = LibGit2Engine()

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("GitKitNetwork-\(UUID().uuidString)")
    }

    @Test func clonesPublicRepositoryOverHTTPS() async throws {
        let directory = temporaryDirectory()
        let progress = ProgressCollector()
        try await engine.clone(
            remoteURL: "https://github.com/octocat/Hello-World.git",
            to: directory,
            options: GitRemoteOptions(progress: { progress.last = $0 })
        )
        let info = try await engine.repositoryInfo(at: directory)
        #expect(info.headCommit != nil)
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("README").path))
        #expect(progress.last?.fractionCompleted == 1)
    }

    /// Uses a passphrase protected key that is not registered at GitHub: the
    /// key must be decrypted and offered, the host key must be presented to
    /// the validator, and the server must reject the key.
    @Test func sshWithUnknownKeyIsRejectedAfterHostKeyCheck() async throws {
        let hostKeys = ProgressCollector()
        let options = GitRemoteOptions(
            credentials: .sshKey(username: "", privateKey: SSHKeyInspectorTests.encryptedKey, publicKey: nil, passphrase: "secret"),
            hostKeyValidator: { host, fingerprint in
                hostKeys.host = "\(host) \(fingerprint)"
                return true
            }
        )
        await #expect(throws: GitError.authenticationFailed) {
            try await engine.clone(remoteURL: "git@github.com:octocat/Hello-World.git", to: temporaryDirectory(), options: options)
        }
        #expect(hostKeys.host?.hasPrefix("github.com SHA256:") == true)
    }

    @Test func wrongPassphraseIsReported() async throws {
        let options = GitRemoteOptions(
            credentials: .sshKey(username: "", privateKey: SSHKeyInspectorTests.encryptedPEMKey, publicKey: nil, passphrase: "wrong")
        )
        let error = await #expect(throws: GitError.self) {
            try await engine.clone(remoteURL: "git@github.com:octocat/Hello-World.git", to: temporaryDirectory(), options: options)
        }
        guard case let .invalidPrivateKey(detail) = error else {
            Issue.record("Expected invalidPrivateKey, got \(String(describing: error))")
            return
        }
        #expect(detail.localizedCaseInsensitiveContains("private key"))
    }

    /// A PEM key whose formatting was damaged while copying (trailing spaces,
    /// no blank line after the headers) is repaired and decrypted.
    @Test func damagedPEMKeyIsRepaired() async throws {
        let damaged = SSHKeyInspectorTests.encryptedPEMKey
            .replacingOccurrences(of: "\n\n", with: "\n")
            .replacingOccurrences(of: "\n", with: "  \r\n")
        let options = GitRemoteOptions(
            credentials: .sshKey(username: "", privateKey: damaged, publicKey: nil, passphrase: "secret")
        )
        // Decrypted and offered; GitHub does not know the key.
        await #expect(throws: GitError.authenticationFailed) {
            try await engine.clone(remoteURL: "git@github.com:octocat/Hello-World.git", to: temporaryDirectory(), options: options)
        }
    }

    @Test func unknownHostIsReportedAsNetworkError() async throws {
        await #expect {
            try await engine.clone(remoteURL: "https://invalid.example.invalid/repo.git", to: temporaryDirectory(), options: GitRemoteOptions())
        } throws: { error in
            if case .network(.hostNotFound, _) = error as? GitError { return true }
            return false
        }
    }

    @Test func untrustedCertificateIsReported() async throws {
        await #expect {
            try await engine.clone(remoteURL: "https://self-signed.badssl.com/repo.git", to: temporaryDirectory(), options: GitRemoteOptions())
        } throws: { error in
            if case .network(.untrustedCertificate, _) = error as? GitError { return true }
            return false
        }
    }

    @Test func rejectedHostKeyAbortsConnection() async throws {
        let options = GitRemoteOptions(
            credentials: .sshKey(username: "", privateKey: SSHKeyInspectorTests.plainKey, publicKey: nil, passphrase: nil),
            hostKeyValidator: { _, _ in false }
        )
        await #expect {
            try await engine.clone(remoteURL: "git@github.com:octocat/Hello-World.git", to: temporaryDirectory(), options: options)
        } throws: { error in
            if case .hostKeyRejected(host: "github.com", _) = error as? GitError { return true }
            return false
        }
    }
}

/// Collects values from background callbacks.
private final class ProgressCollector: @unchecked Sendable {
    var last: GitTransferProgress?
    var host: String?
}
