//
//  KeychainTests.swift
//  gitmonTests
//

import Foundation
import Security
import Testing
@testable import gitmon

/// The real Keychain, under a service name of its own.
@Suite("Keychain")
final class KeychainTests {

    private let service = "nl.itmon.gitmonTests.\(UUID().uuidString)"
    private let id = UUID()
    private var store: KeychainCredentialStore { KeychainCredentialStore(service: service) }

    deinit {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
    }

    @Test func storesChangesAndRemoves() throws {
        #expect(try store.secret(.password, for: id) == nil)
        try store.setSecret("één", kind: .password, for: id)
        try store.setSecret("twee", kind: .password, for: id)
        try store.setSecret("key", kind: .privateKey, for: id)
        #expect(try store.secret(.password, for: id) == "twee")
        #expect(try store.secret(.privateKey, for: id) == "key")
        try store.setSecret("", kind: .password, for: id)
        #expect(try store.secret(.password, for: id) == nil)
    }

    @Test func removesSecretsOfOneRepository() throws {
        let other = UUID()
        for kind in SecretKind.allCases { try store.setSecret("a", kind: kind, for: id) }
        try store.setSecret("b", kind: .password, for: other)
        try store.removeAllSecrets(for: id)
        for kind in SecretKind.allCases { #expect(try store.secret(kind, for: id) == nil) }
        #expect(try store.secret(.password, for: other) == "b")
    }

    /// Readable only while unlocked, and never on another device.
    @Test func secretsStayOnThisDevice() throws {
        try store.setSecret("a", kind: .password, for: id)
        var result: AnyObject?
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecReturnAttributes: true,
        ]
        try #require(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        #expect(attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
    }
}
