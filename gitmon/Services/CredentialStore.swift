//
//  CredentialStore.swift
//  gitmon
//

import Foundation
import Security

/// The kinds of secrets stored per repository.
enum SecretKind: String, CaseIterable {
    case password
    case privateKey
    case passphrase
}

/// Secure storage of repository secrets.
protocol CredentialStoring {
    func secret(_ kind: SecretKind, for repositoryID: UUID) throws -> String?
    /// Stores `value`; a nil or empty value removes the secret.
    func setSecret(_ value: String?, kind: SecretKind, for repositoryID: UUID) throws
    func removeAllSecrets(for repositoryID: UUID) throws
}

/// Errors of the Keychain store.
struct KeychainError: Error, Equatable {
    let status: OSStatus
}

/// `CredentialStoring` implementation backed by the iOS Keychain.
///
/// Items are generic passwords that are only accessible while the device is
/// unlocked and never leave this device (no iCloud Keychain sync, not part of
/// backups restored to another device).
struct KeychainCredentialStore: CredentialStoring {

    /// Keychain service name, groups all items of the app.
    let service: String

    init(service: String = Bundle.main.bundleIdentifier ?? "nl.itmon.gitmon") {
        self.service = service
    }

    func secret(_ kind: SecretKind, for repositoryID: UUID) throws -> String? {
        var query = baseQuery(kind, repositoryID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            return (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError(status: status)
        }
    }

    func setSecret(_ value: String?, kind: SecretKind, for repositoryID: UUID) throws {
        guard let value, !value.isEmpty else {
            try delete(baseQuery(kind, repositoryID))
            return
        }
        let data = Data(value.utf8)
        let query = baseQuery(kind, repositoryID)
        let update: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError(status: addStatus) }
        } else if status != errSecSuccess {
            throw KeychainError(status: status)
        }
    }

    func removeAllSecrets(for repositoryID: UUID) throws {
        for kind in SecretKind.allCases {
            try delete(baseQuery(kind, repositoryID))
        }
    }

    // MARK: - Private

    private func baseQuery(_ kind: SecretKind, _ repositoryID: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(repositoryID.uuidString).\(kind.rawValue)",
        ]
    }

    private func delete(_ query: [String: Any]) throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
    }
}

/// In-memory store for previews and tests.
final class InMemoryCredentialStore: CredentialStoring {
    private var values: [String: String] = [:]

    func secret(_ kind: SecretKind, for repositoryID: UUID) throws -> String? {
        values["\(repositoryID).\(kind)"]
    }

    func setSecret(_ value: String?, kind: SecretKind, for repositoryID: UUID) throws {
        values["\(repositoryID).\(kind)"] = (value?.isEmpty ?? true) ? nil : value
    }

    func removeAllSecrets(for repositoryID: UUID) throws {
        SecretKind.allCases.forEach { values["\(repositoryID).\($0)"] = nil }
    }
}
