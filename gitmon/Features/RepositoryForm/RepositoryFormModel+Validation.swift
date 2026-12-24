//
//  RepositoryFormModel+Validation.swift
//  gitmon
//
//  Checks what the user entered, including imported and pasted private keys.
//

import Foundation
import GitKit

extension RepositoryFormModel {

    /// Information about the entered private key (nil if none or invalid).
    var keyInfo: SSHKeyInspector.KeyInfo? { SSHKeyInspector.inspect(privateKey) }

    /// The first problem that prevents saving, as localized text.
    var validationMessage: String? {
        guard let parsedURL else { return L10n.tr("form.validation.url") }
        guard parsedURL.hasPath else { return L10n.tr("form.validation.path") }
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return L10n.tr("form.validation.name") }
        switch authentication {
        case .none:
            return nil
        case .password:
            if parsedURL.isPlainHTTP { return L10n.tr("form.validation.insecure") }
            if password.isEmpty { return L10n.tr("form.validation.password") }
            if transport == .https && username.isEmpty { return L10n.tr("form.validation.username") }
        case .sshKey:
            guard let keyInfo else { return L10n.tr("form.validation.key") }
            if keyInfo.isEncrypted && savesPassphrase && passphrase.isEmpty {
                return L10n.tr("form.validation.passphrase")
            }
        }
        return nil
    }

    var canSave: Bool { validationMessage == nil }

    /// Reads a private key from a file picked in the document picker.
    func importPrivateKey(from url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
            throw FormError.unreadableKeyFile
        }
        try usePrivateKey(text)
    }

    /// Accepts a pasted or imported key after validating it.
    ///
    /// The key is stored in normalised form: copy & paste from mail, notes or
    /// web pages often adds trailing spaces, Windows line endings or removes
    /// the blank line after PEM headers, which OpenSSL would reject.
    func usePrivateKey(_ text: String?) throws {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw FormError.emptyClipboard
        }
        guard let normalized = SSHKeyInspector.normalize(text) else {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("ssh-") || trimmed.hasPrefix("ecdsa-") || trimmed.contains("PUBLIC KEY") {
                throw FormError.publicKeyInsteadOfPrivateKey
            }
            throw FormError.invalidPrivateKey
        }
        privateKey = normalized
    }
}
