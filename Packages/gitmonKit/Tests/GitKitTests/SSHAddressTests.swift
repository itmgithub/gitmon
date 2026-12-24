//
//  SSHAddressTests.swift
//  GitKitTests
//

import Testing
@testable import GitKit

/// Path, user and "not found" handling of SSH remotes.
@Suite("SSH addresses")
struct SSHAddressTests {

    @Test(arguments: [
        ("ssh://git@example.com/home/git/base/repo.git", "/home/git/base/repo.git"),
        ("ssh://git@example.com/~/base/repo.git", "/~/base/repo.git"),
        ("git@example.com:base/repo.git", "base/repo.git"),
    ])
    func acceptsFullAndHomeDirectoryPaths(_ value: String, _ path: String) throws {
        let url = try #require(RemoteURL(value))
        #expect(url.transport == .ssh)
        #expect(url.user == "git")
        #expect(url.host == "example.com")
        #expect(url.path == path)
        #expect(url.hasPath)
    }

    @Test(arguments: ["ssh://git@example.com", "ssh://git@example.com/", "https://example.com"])
    func noticesMissingPath(_ value: String) throws {
        #expect(try #require(RemoteURL(value)).hasPath == false)
    }

    /// This used to be read as the server `ssh`, without a user.
    @Test func rejectsMixOfBothNotations() {
        #expect(RemoteURL("ssh://git@example.com:base/repo.git") == nil)
    }

    @Test(arguments: [
        // remote, configured, from the URL, expected
        ("ssh://git@example.com/a.git", "bob", "git", "git"),
        ("git@example.com:a.git", "", "git", "git"),
        ("ssh://example.com/a.git", "bob", nil, "bob"),
        ("https://git@example.com/a.git", "bob", "git", "bob"),
        ("https://git@example.com/a.git", "", "git", "git"),
        ("ssh://example.com/a.git", "", nil, nil),
    ] as [(String, String, String?, String?)])
    func userInSSHAddressWins(_ remote: String, _ configured: String, _ fromURL: String?, _ expected: String?) throws {
        let context = try RemoteCallbackContext(options: GitRemoteOptions(), remoteURL: remote)
        #expect(context.signInUser(configured: configured, fromURL: fromURL) == expected)
    }

    @Test(arguments: [
        "fatal: '/base/repo.git' does not appear to be a git repository",
        "ERROR: Repository not found.",
    ])
    func recognizesMissingRepository(_ message: String) {
        #expect(NetworkFailure.classify(message: message, isTransportError: true) == .repositoryNotFound)
    }
}
