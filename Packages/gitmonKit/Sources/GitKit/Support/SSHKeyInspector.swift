//
//  SSHKeyInspector.swift
//  GitKit
//

import Foundation

/// Offline inspection and normalisation of SSH private keys.
///
/// Keys that are copied from mail, notes, chat or web pages often arrive with
/// damaged formatting: trailing spaces, Windows line endings, invisible
/// zero-width characters, a missing blank line after the PEM headers or even
/// all lines joined into one. OpenSSL (used by libssh2) is strict and rejects
/// such keys with "Unsupported private key file format". ``normalize(_:)``
/// rebuilds the canonical text so the key is accepted.
public enum SSHKeyInspector {

    /// The container format of a private key.
    public enum Format: Sendable, Equatable {
        /// `-----BEGIN OPENSSH PRIVATE KEY-----` (default of modern ssh-keygen).
        case openSSH
        /// Classic PEM, for example `RSA`, `EC`, `DSA` or PKCS#8 (`PKCS8`).
        case pem(type: String)
    }

    /// Result of an inspection.
    public struct KeyInfo: Sendable, Equatable {
        public var format: Format
        /// `true` when the key is protected with a passphrase.
        public var isEncrypted: Bool
    }

    /// Inspects `key`; returns nil when it does not look like a private key.
    public static func inspect(_ key: String) -> KeyInfo? {
        parse(key)?.info
    }

    /// Returns the key in canonical form (headers on their own lines, a blank
    /// line after PEM headers, base64 wrapped at 64 or 70 characters, `\n`
    /// line endings), or nil when `key` is not a private key.
    public static func normalize(_ key: String) -> String? {
        parse(key)?.canonical
    }

    // MARK: - Parsing

    private struct ParsedKey {
        let info: KeyInfo
        let canonical: String
    }

    private static func parse(_ key: String) -> ParsedKey? {
        // Remove characters that are invisible but break parsing.
        let invisible: Set<Character> = ["\u{200B}", "\u{200C}", "\u{200D}", "\u{FEFF}", "\u{2060}"]
        let text = String(key.filter { !invisible.contains($0) })

        // Tolerant markers: extra whitespace inside the dashes is accepted.
        let beginPattern = /-----\s*BEGIN\s+([A-Z0-9 ]*?)\s*PRIVATE\s+KEY\s*-----/
        let endPattern = /-----\s*END\s+([A-Z0-9 ]*?)\s*PRIVATE\s+KEY\s*-----/
        guard let begin = text.firstMatch(of: beginPattern),
              let end = text[begin.range.upperBound...].firstMatch(of: endPattern) else { return nil }
        let label = normalizedLabel(begin.output.1)
        guard normalizedLabel(end.output.1) == label else { return nil }

        // Everything between the markers, split on any whitespace.
        var tokens = text[begin.range.upperBound..<end.range.lowerBound]
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        // PEM headers ("Proc-Type: 4,ENCRYPTED", "DEK-Info: AES-128-CBC,…").
        var headers: [String] = []
        while let name = tokens.first, name.hasSuffix(":"), tokens.count >= 2 {
            headers.append("\(name) \(tokens[1])")
            tokens.removeFirst(2)
        }

        let base64 = tokens.joined()
        guard !base64.isEmpty, let data = Data(base64Encoded: base64) else { return nil }

        let info: KeyInfo
        let lineLength: Int
        switch label {
        case "OPENSSH":
            guard let encrypted = openSSHKeyIsEncrypted(data) else { return nil }
            info = KeyInfo(format: .openSSH, isEncrypted: encrypted)
            lineLength = 70 // like ssh-keygen
        case "ENCRYPTED":
            info = KeyInfo(format: .pem(type: "PKCS8"), isEncrypted: true)
            lineLength = 64
        default:
            let encrypted = headers.contains { $0.uppercased().hasPrefix("PROC-TYPE:") && $0.uppercased().contains("ENCRYPTED") }
            info = KeyInfo(format: .pem(type: label.isEmpty ? "PKCS8" : label), isEncrypted: encrypted)
            lineLength = 64
        }

        let marker = label.isEmpty ? "PRIVATE KEY" : "\(label) PRIVATE KEY"
        var lines = ["-----BEGIN \(marker)-----"]
        if !headers.isEmpty {
            lines += headers
            lines.append("") // OpenSSL requires a blank line after the headers
        }
        lines += wrap(base64, every: lineLength)
        lines.append("-----END \(marker)-----")
        return ParsedKey(info: info, canonical: lines.joined(separator: "\n") + "\n")
    }

    private static func normalizedLabel(_ label: Substring) -> String {
        label.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func wrap(_ text: String, every length: Int) -> [String] {
        var lines: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: length, limitedBy: text.endIndex) ?? text.endIndex
            lines.append(String(text[index..<next]))
            index = next
        }
        return lines
    }

    /// Reads the cipher name of an `openssh-key-v1` structure; any cipher
    /// other than `none` means the key is encrypted.
    private static func openSSHKeyIsEncrypted(_ data: Data) -> Bool? {
        let magic = Array("openssh-key-v1".utf8) + [0]
        let bytes = [UInt8](data)
        guard bytes.count > magic.count + 4, Array(bytes[0..<magic.count]) == magic else { return nil }

        // uint32 big endian length followed by the cipher name.
        let offset = magic.count
        let length = bytes[offset..<offset + 4].reduce(0) { ($0 << 8) | Int($1) }
        guard length > 0, offset + 4 + length <= bytes.count else { return nil }
        let cipher = String(decoding: bytes[(offset + 4)..<(offset + 4 + length)], as: UTF8.self)
        return cipher != "none"
    }
}
