//
//  GitModels.swift
//  GitKit
//
//  Value types exchanged between the git engine and its clients. They are
//  deliberately free of any libgit2 types so that callers (and tests) never
//  have to deal with the C API.
//

import Foundation

/// The identity used as author and committer of new commits.
public struct GitSignature: Sendable, Hashable {
    public var name: String
    public var email: String

    public init(name: String, email: String) {
        self.name = name
        self.email = email
    }
}

/// Credentials used to authenticate against a remote.
///
/// Secrets are only kept in memory for the duration of an operation; storing
/// them securely is the responsibility of the caller (the app uses the
/// Keychain).
public enum GitCredentials: Sendable, Equatable {
    /// Anonymous access (public HTTPS repositories).
    case none
    /// Username/password (or token) authentication. Works for HTTPS and for
    /// SSH servers that allow password authentication.
    case userPassword(username: String, password: String)
    /// SSH public key authentication with an in-memory private key.
    ///
    /// - Parameters:
    ///   - username: The SSH user (usually `git`). When empty, the user from
    ///     the remote URL is used.
    ///   - privateKey: The private key in PEM or OpenSSH format.
    ///   - publicKey: Optional public key; derived from the private key when nil.
    ///   - passphrase: Passphrase of an encrypted private key.
    case sshKey(username: String, privateKey: String, publicKey: String?, passphrase: String?)
}

/// Decides whether an SSH host key is trusted.
///
/// - Parameters:
///   - host: The host name of the server.
///   - fingerprint: The SHA-256 fingerprint in OpenSSH notation (`SHA256:…`).
/// - Returns: `true` to continue connecting, `false` to abort.
public typealias GitHostKeyValidator = @Sendable (_ host: String, _ fingerprint: String) -> Bool

/// Progress of a network transfer (clone, fetch).
public struct GitTransferProgress: Sendable, Equatable {
    public var totalObjects: Int
    public var receivedObjects: Int
    public var indexedObjects: Int
    public var receivedBytes: Int

    public init(totalObjects: Int, receivedObjects: Int, indexedObjects: Int, receivedBytes: Int) {
        self.totalObjects = totalObjects
        self.receivedObjects = receivedObjects
        self.indexedObjects = indexedObjects
        self.receivedBytes = receivedBytes
    }

    /// Overall progress between 0 and 1 (receiving and indexing weigh equally).
    public var fractionCompleted: Double {
        guard totalObjects > 0 else { return 0 }
        return Double(receivedObjects + indexedObjects) / Double(totalObjects * 2)
    }
}

/// Options for operations that talk to a remote.
public struct GitRemoteOptions: Sendable {
    public var credentials: GitCredentials
    /// Validates SSH host keys. When nil every host key is accepted.
    public var hostKeyValidator: GitHostKeyValidator?
    /// Receives transfer progress. Called on a background queue.
    public var progress: (@Sendable (GitTransferProgress) -> Void)?

    public init(
        credentials: GitCredentials = .none,
        hostKeyValidator: GitHostKeyValidator? = nil,
        progress: (@Sendable (GitTransferProgress) -> Void)? = nil
    ) {
        self.credentials = credentials
        self.hostKeyValidator = hostKeyValidator
        self.progress = progress
    }
}

/// A commit, as shown to the user.
public struct GitCommitInfo: Sendable, Hashable, Identifiable {
    /// Full hexadecimal object id.
    public var id: String
    /// First line of the commit message.
    public var summary: String
    /// Complete commit message.
    public var message: String
    public var authorName: String
    public var authorEmail: String
    public var date: Date
    /// Object ids of the parent commits (two or more for a merge commit).
    public var parentIDs: [String]

    public init(
        id: String, summary: String, message: String, authorName: String, authorEmail: String,
        date: Date, parentIDs: [String] = []
    ) {
        self.id = id
        self.summary = summary
        self.message = message
        self.authorName = authorName
        self.authorEmail = authorEmail
        self.date = date
        self.parentIDs = parentIDs
    }

    /// `true` for a commit with more than one parent.
    public var isMerge: Bool { parentIDs.count > 1 }

    /// Abbreviated object id (7 characters), like `git log --oneline`.
    public var shortID: String { String(id.prefix(7)) }
}

/// Summary information about a local repository.
public struct GitRepositoryInfo: Sendable, Hashable {
    /// Current branch name, nil when HEAD is detached.
    public var branch: String?
    /// `true` when the repository has no commits yet.
    public var isEmpty: Bool
    public var isHeadDetached: Bool
    /// The commit HEAD points to (nil for an empty repository).
    public var headCommit: GitCommitInfo?
    /// URL of the `origin` remote.
    public var remoteURL: String?
    /// Upstream branch, for example `origin/main`.
    public var upstreamBranch: String?
    /// Commits on the local branch that are not on the upstream branch.
    public var ahead: Int
    /// Commits on the upstream branch that are not on the local branch.
    public var behind: Int
    /// `true` while a merge (with conflicts) is in progress.
    public var isMerging: Bool

    public init(
        branch: String? = nil, isEmpty: Bool = false, isHeadDetached: Bool = false,
        headCommit: GitCommitInfo? = nil, remoteURL: String? = nil, upstreamBranch: String? = nil,
        ahead: Int = 0, behind: Int = 0, isMerging: Bool = false
    ) {
        self.branch = branch
        self.isEmpty = isEmpty
        self.isHeadDetached = isHeadDetached
        self.headCommit = headCommit
        self.remoteURL = remoteURL
        self.upstreamBranch = upstreamBranch
        self.ahead = ahead
        self.behind = behind
        self.isMerging = isMerging
    }
}

/// The kind of change of a file, either in the index or in the working tree.
public enum GitChange: String, Sendable, Hashable, CaseIterable {
    case added
    case modified
    case deleted
    case renamed
    case typeChanged
    case untracked
    case conflicted
}

/// Status of a single path, comparable to one line of `git status --short`.
public struct GitFileStatus: Sendable, Hashable, Identifiable {
    /// Path relative to the root of the working copy, using `/` separators.
    public var path: String
    /// Change between HEAD and the index (staged change).
    public var staged: GitChange?
    /// Change between the index and the working tree (unstaged change).
    public var unstaged: GitChange?

    public var id: String { path }

    public init(path: String, staged: GitChange?, unstaged: GitChange?) {
        self.path = path
        self.staged = staged
        self.unstaged = unstaged
    }

    /// `true` when there is something left to stage (`git add`).
    public var hasUnstagedChanges: Bool { unstaged != nil }

    /// The most relevant change, preferring the working tree state.
    public var effectiveChange: GitChange? { unstaged ?? staged }
}

/// A file changed by a commit, compared to its first parent.
public struct GitCommitChange: Sendable, Hashable, Identifiable {
    /// Path after the commit (for deletions: the removed path).
    public var path: String
    /// Previous path of a renamed file.
    public var oldPath: String?
    /// `added`, `modified`, `deleted`, `renamed` or `typeChanged`.
    public var change: GitChange

    public var id: String { path }

    public init(path: String, oldPath: String? = nil, change: GitChange) {
        self.path = path
        self.oldPath = oldPath
        self.change = change
    }
}

/// Outcome of a pull.
public enum GitPullResult: Sendable, Equatable {
    /// Nothing new on the remote.
    case upToDate
    /// The local branch was moved forward to the remote commit.
    case fastForwarded(GitCommitInfo)
    /// Remote and local changes were merged in a new merge commit.
    case merged(GitCommitInfo)
}
