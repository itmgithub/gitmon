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
///  * `ssh://[user@]host[:port]/path.git`
///  * scp-like `user@host:path.git`
public struct RemoteURL: Sendable, Equatable {
    public var transport: RemoteTransport
    public var host: String
    /// User embedded in the URL (`git` in `ssh://git@git.example.com/org/repo.git`).
    public var user: String?
    public var path: String

    /// Parses `string`; returns nil when it is not a supported remote URL.
    public init?(_ string: String) {
        let value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains(" ") else { return nil }

        if let components = URLComponents(string: value), let scheme = components.scheme?.lowercased(),
           value.contains("://") {
            switch scheme {
            case "https", "http": transport = .https
            case "ssh", "git+ssh", "ssh+git": transport = .ssh
            default: return nil
            }
            guard let host = components.host, !host.isEmpty else { return nil }
            self.host = host
            self.user = components.user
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

    /// Suggested display name: the last path component without `.git`.
    public var repositoryName: String {
        let last = path.split(separator: "/").last.map(String.init) ?? host
        return last.hasSuffix(".git") ? String(last.dropLast(4)) : last
    }
}
