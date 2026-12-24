//
//  CredentialSafetyTests.swift
//  GitKitTests
//
//  Credentials only go to the configured server, over an encrypted
//  connection, and do not stay behind in the files of a clone.
//

import Foundation
import Testing
@testable import GitKit

@Suite("Credential safety")
struct CredentialSafetyTests {

    private let password = GitCredentials.userPassword(username: "user", password: "secret")

    private func refusal(
        from configured: String, to url: String, credentials: GitCredentials? = nil
    ) throws -> GitError? {
        let options = GitRemoteOptions(credentials: credentials ?? password)
        return try RemoteCallbackContext(options: options, remoteURL: configured).refusal(toSendCredentialsTo: url)
    }

    @Test(arguments: [
        ("https://example.com/a.git", "https://example.com/a.git"),
        ("https://example.com/a.git", "https://EXAMPLE.com:443/b.git"),
        ("http://example.com/a.git", "https://example.com/a.git"),
        ("ssh://git@example.com:2222/a.git", "ssh://git@example.com:2222/a.git"),
        ("git@example.com:a.git", "git@example.com:a.git"),
        ("git@[::1]:a.git", "git@[::1]:a.git"),
    ])
    func sendsCredentialsToConfiguredServer(_ configured: String, _ url: String) throws {
        #expect(try refusal(from: configured, to: url) == nil)
    }

    @Test(arguments: [
        ("https://evil.example/a.git", "evil.example"),
        ("https://example.com.evil.example/a.git", "example.com.evil.example"),
        ("https://example.com:8443/a.git", "example.com"),
        ("ssh://git@example.com/a.git", "example.com"),
    ])
    func withholdsCredentialsAfterRedirect(_ url: String, _ host: String) throws {
        #expect(try refusal(from: "https://example.com/a.git", to: url) == .redirectedToOtherServer(host: host))
    }

    @Test func withholdsCredentialsOverPlainHTTP() throws {
        let url = "http://example.com/a.git"
        #expect(try refusal(from: url, to: url) == .insecureConnection(host: "example.com"))
        #expect(try refusal(from: url, to: url, credentials: GitCredentials.none) == nil)
    }

    @Test func refusesPasswordInPlainHTTPURL() {
        #expect(throws: GitError.insecureConnection(host: "example.com")) {
            try RemoteCallbackContext(options: GitRemoteOptions(), remoteURL: "http://u:secret@example.com/a.git")
        }
    }

    @Test(arguments: [
        ("https://user:to%40ken@example.com/a.git", "https://user@example.com/a.git"),
        ("https://:token@example.com:8443/a.git?x=1", "https://example.com:8443/a.git?x=1"),
        ("https://user@example.com/a:b@c.git", "https://user@example.com/a:b@c.git"),
        ("https://example.com/a.git", "https://example.com/a.git"),
        ("git@example.com:org/a.git", "git@example.com:org/a.git"),
    ])
    func removesOnlyThePassword(_ url: String, _ expected: String) {
        #expect(RemoteURL.removingPassword(from: url) == expected)
    }

    @Test func parsesPasswordAndPort() throws {
        let url = try #require(RemoteURL("https://user:to%40ken@example.com:8443/a.git"))
        #expect(url.password == "to@ken")
        #expect(url.port == 8443)
        #expect(RemoteURL("https://user:@example.com/a.git")?.password == nil)
    }
}

extension LibGit2EngineTests {

    @Test func changingRemoteURLRemovesPasswordFromClone() async throws {
        try await seedRemote()
        let copy = try await clone("copy")
        let old = "https://user:secret@example.com/a.git"
        try await engine.setRemoteURL(old, at: copy)
        // What a clone from that URL writes to the reflog.
        let log = copy.appendingPathComponent(".git/logs/HEAD")
        try "0 1 Test <t@example.com> 0 +0000\tclone: from \(old)\n".write(to: log, atomically: true, encoding: .utf8)

        try await engine.setRemoteURL("https://user@example.com/a.git", at: copy)

        #expect(try await engine.remoteURL(at: copy) == "https://user@example.com/a.git")
        #expect(try read(".git/logs/HEAD", in: copy).hasSuffix("clone: from https://user@example.com/a.git\n"))
        #expect(try !read(".git/config", in: copy).contains("secret"))
    }
}
