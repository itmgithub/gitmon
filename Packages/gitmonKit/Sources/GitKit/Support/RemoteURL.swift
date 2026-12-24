//
//  RemoteURL.swift
//  GitKit
//

import Foundation

/// The network protocol used to reach a remote.
public enum RemoteTransport: String, Sendable, Codable, CaseIterable {
    case https
    case ssh
}

/// Parses the different notations of git remote URLs.
///
/// Supported notations:
///  * `https://host/path.git` and `http://host/path.git`
///  * `ssh://[user@]host[:port]/path.git`, a path from the root of the server
///  * `ssh://[user@]host[:port]/~/path.git`, from the user's home directory
///  * scp-like `user@host:path.git`, also from the user's home directory
public struct RemoteURL: Sendable, Equatable {
    public var transport: RemoteTransport
    public var host: String
    /// User embedded in the URL (`git` in `ssh://git@git.example.com/org/repo.git`).
    public var user: String?
    /// Password embedded in the URL (`https://user:token@host/…`). It must not
    /// be stored with the URL; see ``removingPassword(from:)``.
    public var password: String?
    /// Port, when the URL names one.
    public var port: Int?
    /// `true` for `http://`: nothing sent to this remote is encrypted.
    public var isPlainHTTP = false
    public var path: String

    /// Parses `string`; returns nil when it is not a supported remote URL.
    public init?(_ string: String) {
        let value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains(" ") else { return nil }

        if value.contains("://") {
            // Also refuses a mix of both SSH notations (`ssh://host:path`),
            // which git does not accept either.
            guard let components = URLComponents(string: value),
                  let scheme = components.scheme?.lowercased() else { return nil }
            switch scheme {
            case "https", "http": transport = .https
            case "ssh", "git+ssh", "ssh+git": transport = .ssh
            default: return nil
            }
            guard let host = components.host, !host.isEmpty else { return nil }
            self.host = host
            self.user = components.user
            self.password = components.password.flatMap { $0.isEmpty ? nil : $0 }
            self.port = components.port
            self.isPlainHTTP = scheme == "http"
            self.path = components.path
            return
        }

        // scp-like syntax: [user@]host:path (no scheme, a colon before any slash)
        guard let colon = value.firstIndex(of: ":") else { return nil }
        let hostPart = value[..<colon]
        let pathPart = value[value.index(after: colon)...]
        guard !hostPart.isEmpty, !pathPart.isEmpty, !hostPart.contains("/") else { return nil }
        transport = .ssh
        if let at = hostPart.lastIndex(of: "@") {
            user = String(hostPart[..<at])
            host = String(hostPart[hostPart.index(after: at)...])
        } else {
            user = nil
            host = String(hostPart)
        }
        guard !host.isEmpty else { return nil }
        path = String(pathPart)
    }

    /// `true` when `other` is the server this URL points to, so credentials
    /// meant for this URL may be sent to it. The step from `http` to `https`
    /// on the same host counts as the same server.
    public func isSameServer(as other: RemoteURL) -> Bool {
        guard transport == other.transport, host.lowercased() == other.host.lowercased() else { return false }
        if isPlainHTTP && !other.isPlainHTTP && port == nil && other.port == nil { return true }
        return effectivePort == other.effectivePort
    }

    private var effectivePort: Int {
        port ?? (transport == .ssh ? 22 : isPlainHTTP ? 80 : 443)
    }

    /// `string` without the password in its user info; everything else,
    /// including the user name, is left as it was typed.
    public static func removingPassword(from string: String) -> String {
        guard let scheme = string.range(of: "://") else { return string }
        let rest = string[scheme.upperBound...]
        let authority = rest.prefix { !"/?#".contains($0) }
        guard let at = authority.lastIndex(of: "@"),
              let colon = authority[..<at].firstIndex(of: ":") else { return string }
        let user = authority[..<colon]
        return string[..<scheme.upperBound] + (user.isEmpty ? "" : "\(user)@") + string[string.index(after: at)...]
    }

    /// `false` when the URL stops after the server name.
    public var hasPath: Bool { path.contains { $0 != "/" } }

    /// Suggested display name: the last path component without `.git`.
    public var repositoryName: String {
        let last = path.split(separator: "/").last.map(String.init) ?? host
        return last.hasSuffix(".git") ? String(last.dropLast(4)) : last
    }
}
