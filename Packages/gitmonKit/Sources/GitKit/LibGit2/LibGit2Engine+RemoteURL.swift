//
//  LibGit2Engine+RemoteURL.swift
//  GitKit
//
//  Reading and changing the URL of the `origin` remote.
//

import Foundation
import Clibgit2

extension LibGit2Engine {

    public func remoteURL(at directory: URL) async throws -> String? {
        try await perform {
            try self.withRepository(at: directory) { self.remoteURL(of: $0) }
        }
    }

    public func setRemoteURL(_ url: String, at directory: URL) async throws {
        try await perform {
            try self.withRepository(at: directory) { repository in
                let previous = self.remoteURL(of: repository)
                // Clean the reflogs first: if that fails, the old URL is still
                // in place and the next attempt finds the password again.
                if let previous, RemoteURL(previous)?.password != nil {
                    try Self.replaceInReflogs(
                        previous, with: RemoteURL.removingPassword(from: previous), directory: directory
                    )
                }
                try check(git_remote_set_url(repository, self.remoteName, url))
            }
        }
    }

    /// A clone writes "clone: from <url>" to the reflogs, password included.
    private static func replaceInReflogs(_ text: String, with replacement: String, directory: URL) throws {
        let logs = directory.appendingPathComponent(".git/logs")
        let files = FileManager.default.enumerator(at: logs, includingPropertiesForKeys: [.isRegularFileKey])
        while let file = files?.nextObject() as? URL {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            var data = try Data(contentsOf: file)
            var changed = false
            while let range = data.range(of: Data(text.utf8)) {
                data.replaceSubrange(range, with: Data(replacement.utf8))
                changed = true
            }
            if changed { try data.write(to: file, options: .atomic) }
        }
    }
}
