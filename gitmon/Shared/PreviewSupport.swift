//
//  PreviewSupport.swift
//  gitmon
//
//  Sample data for SwiftUI previews. ``PreviewGitEngine`` answers every git
//  call with fixed data instead of touching libgit2, and ``PreviewData``
//  writes a small working copy into the preview workspace, so repository
//  screens show files, statuses and history without a network or a real
//  repository.
//

import SwiftUI
import GitKit

/// A ``GitEngine`` that returns fixed sample data. Write operations succeed
/// without doing anything.
nonisolated struct PreviewGitEngine: GitEngine {

    static let commits: [GitCommitInfo] = [
        GitCommitInfo(
            id: "9f3c2a1b7d4e5f60718293a4b5c6d7e8f9012345", summary: "Add markdown preview",
            message: "Add markdown preview\n\nRenders headings, lists, code blocks and tables.",
            authorName: "Ada Lovelace", authorEmail: "ada@example.com",
            date: Date(timeIntervalSince1970: 1_765_000_000), parentIDs: ["4b1d0c9e8f7a6b5c4d3e2f1a0b9c8d7e6f5a4b3c"]
        ),
        GitCommitInfo(
            id: "4b1d0c9e8f7a6b5c4d3e2f1a0b9c8d7e6f5a4b3c", summary: "Merge branch 'hex-editor'",
            message: "Merge branch 'hex-editor'",
            authorName: "Grace Hopper", authorEmail: "grace@example.com",
            date: Date(timeIntervalSince1970: 1_764_900_000),
            parentIDs: ["1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d", "0f1e2d3c4b5a69788796a5b4c3d2e1f00f1e2d3c"]
        ),
        GitCommitInfo(
            id: "1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d", summary: "Initial commit",
            message: "Initial commit",
            authorName: "Ada Lovelace", authorEmail: "ada@example.com",
            date: Date(timeIntervalSince1970: 1_764_800_000)
        ),
    ]

    static let statuses: [GitFileStatus] = [
        GitFileStatus(path: "README.md", staged: nil, unstaged: .modified),
        GitFileStatus(path: "Sources/App.swift", staged: .added, unstaged: nil),
        GitFileStatus(path: "notes.txt", staged: nil, unstaged: .untracked),
    ]

    func clone(remoteURL: String, to directory: URL, options: GitRemoteOptions) async throws {}

    func repositoryInfo(at directory: URL) async throws -> GitRepositoryInfo {
        GitRepositoryInfo(
            branch: "main", headCommit: Self.commits.first, remoteURL: "git@github.com:example/gitmon.git",
            upstreamBranch: "origin/main", ahead: 1
        )
    }

    func remoteURL(at directory: URL) async throws -> String? { "git@github.com:example/gitmon.git" }

    func setRemoteURL(_ url: String, at directory: URL) async throws {}

    func status(at directory: URL) async throws -> [GitFileStatus] { Self.statuses }

    func branches(at directory: URL) async throws -> [GitBranch] {
        [
            GitBranch(name: "main", isCurrent: true, commit: Self.commits[0], upstream: "origin/main", ahead: 1),
            GitBranch(name: "main", isRemote: true, commit: Self.commits[1]),
            GitBranch(name: "hex-editor", isRemote: true, commit: Self.commits[2]),
        ]
    }

    func createBranch(named name: String, at directory: URL) async throws {}

    func switchBranch(to name: String, at directory: URL) async throws {}

    func fetch(at directory: URL, options: GitRemoteOptions) async throws {}

    func log(at directory: URL, scope: GitLogScope, skip: Int, limit: Int) async throws -> [GitCommitInfo] {
        Array(Self.commits.dropFirst(skip).prefix(limit))
    }

    func changes(inCommit commitID: String, at directory: URL) async throws -> [GitCommitChange] {
        [
            GitCommitChange(path: "README.md", change: .modified),
            GitCommitChange(path: "Sources/Markdown.swift", change: .added),
            GitCommitChange(path: "Sources/Viewer.swift", oldPath: "Sources/Preview.swift", change: .renamed),
        ]
    }

    func add(paths: [String], at directory: URL) async throws {}

    func addAll(at directory: URL) async throws {}

    func commit(message: String, author: GitSignature, at directory: URL) async throws -> GitCommitInfo {
        Self.commits[0]
    }

    func pull(at directory: URL, author: GitSignature, options: GitRemoteOptions) async throws -> GitPullResult {
        .upToDate
    }

    func push(at directory: URL, options: GitRemoteOptions) async throws {}
}

/// A sample repository with a working copy on disk, for previews.
enum PreviewData {

    static let repository = RepositoryConfiguration(
        name: "gitmon", remoteURL: "git@github.com:example/gitmon.git", authentication: .sshKey,
        username: "git", authorName: "Ada Lovelace", authorEmail: "ada@example.com"
    )

    /// Dependencies that know ``repository``.
    static func dependencies() -> AppDependencies {
        AppDependencies.preview([repository])
    }

    /// The session of ``repository``, with sample files in its working copy.
    static func session(in dependencies: AppDependencies = dependencies()) -> RepositorySession {
        writeSampleFiles(to: dependencies.workspace.workingCopyURL(for: repository.id))
        let session = dependencies.session(for: repository)
        Task { await session.refresh() }
        return session
    }

    /// Path of the markdown sample file.
    static let markdownPath = "README.md"

    private static func writeSampleFiles(to root: URL) {
        let files: [String: Data] = [
            "README.md": Data("# gitmon\n\nA *git* client for iPhone.\n\n- clone\n- commit\n- push\n".utf8),
            "notes.txt": Data("Plain text notes.\n".utf8),
            "Sources/App.swift": Data("import SwiftUI\n\n@main\nstruct App {}\n".utf8),
            "logo.bin": Data((0...255).map { UInt8($0) }),
        ]
        let fileManager = FileManager.default
        // A `.git` directory makes the workspace treat the folder as cloned.
        try? fileManager.createDirectory(at: root.appendingPathComponent(".git"), withIntermediateDirectories: true)
        for (path, data) in files {
            let url = root.appendingPathComponent(path)
            try? fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url)
        }
    }
}

extension View {
    /// Injects everything the app's views read from the environment.
    func previewEnvironment(_ dependencies: AppDependencies) -> some View {
        environment(dependencies)
            .environment(dependencies.repositoryStore)
            .environment(dependencies.localization)
            .environment(Router())
    }
}
