//
//  RepositorySession.swift
//  gitmon
//

import Foundation
import Observation
import GitKit

/// View model for one repository: owns its git state and runs git operations.
///
/// All repository screens (overview, folders, file viewer, editors, commit)
/// share the same session, so a change made in one screen – for example
/// saving a file – is immediately reflected everywhere (the "U" marker).
@Observable
final class RepositorySession {

    /// The git operation that is currently running.
    enum Operation: Equatable {
        case cloning, pulling, pushing, committing, staging
    }

    /// An error shown to the user.
    struct AlertContent: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        /// Offer to forget the stored SSH host key (after a host key change).
        var offersHostKeyReset = false
    }

    let repositoryID: UUID
    let files: WorkingCopyFiles

    private(set) var configuration: RepositoryConfiguration
    private(set) var info: GitRepositoryInfo?
    /// Git status per relative path.
    private(set) var statuses: [String: GitFileStatus] = [:]
    private(set) var hasWorkingCopy: Bool
    private(set) var operation: Operation?
    private(set) var transferProgress: GitTransferProgress?
    /// Incremented whenever files on disk may have changed, so directory
    /// listings know they have to reload.
    private(set) var contentVersion = 0

    /// Set while the app waits for the user to enter the SSH key passphrase.
    private(set) var passphraseRequest: PassphraseRequest?

    /// A request to enter the passphrase of the SSH key.
    struct PassphraseRequest: Identifiable {
        let id = UUID()
        /// The previous attempt failed (wrong passphrase).
        var isRetry = false
    }

    var alert: AlertContent?
    /// Short confirmation message ("Pushed to origin/main").
    var notice: String?

    @ObservationIgnored private let engine: GitEngine
    @ObservationIgnored private let store: RepositoryStore
    @ObservationIgnored private let credentials: CredentialStoring
    @ObservationIgnored private let workspace: Workspace
    @ObservationIgnored private var hostKeyRecorder: HostKeyRecorder?
    @ObservationIgnored private var passphraseContinuation: CheckedContinuation<String, Error>?
    /// The passphrase of the running operation was entered by the user.
    @ObservationIgnored private var askedForPassphrase = false
    /// The previously entered passphrase was rejected; the next prompt says so.
    @ObservationIgnored private var lastPassphraseWasWrong = false

    init(
        configuration: RepositoryConfiguration, engine: GitEngine, store: RepositoryStore,
        credentials: CredentialStoring, workspace: Workspace
    ) {
        self.repositoryID = configuration.id
        self.configuration = configuration
        self.engine = engine
        self.store = store
        self.credentials = credentials
        self.workspace = workspace
        self.files = WorkingCopyFiles(rootDirectory: workspace.workingCopyURL(for: configuration.id))
        self.hasWorkingCopy = workspace.hasWorkingCopy(for: configuration.id)
    }

    // MARK: - Derived state

    var isBusy: Bool { operation != nil }

    /// All changed paths, sorted.
    var changes: [GitFileStatus] {
        statuses.values.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    var hasUnstagedChanges: Bool { statuses.values.contains { $0.unstaged != nil } }

    func status(forPath path: String) -> GitFileStatus? { statuses[path] }

    /// `true` when any file below the directory has changes.
    func directoryContainsChanges(_ path: String) -> Bool {
        let prefix = path + "/"
        return statuses.keys.contains { $0.hasPrefix(prefix) }
    }

    // MARK: - Loading

    /// Re-reads configuration, repository info and status.
    func refresh() async {
        if let latest = store.repository(with: repositoryID) { configuration = latest }
        hasWorkingCopy = workspace.hasWorkingCopy(for: repositoryID)
        guard hasWorkingCopy else {
            info = nil
            statuses = [:]
            return
        }
        do {
            let directory = files.rootDirectory
            async let loadedInfo = engine.repositoryInfo(at: directory)
            async let loadedStatus = engine.status(at: directory)
            info = try await loadedInfo
            statuses = Dictionary(try await loadedStatus.map { ($0.path, $0) }, uniquingKeysWith: { $1 })
        } catch {
            present(error)
        }
    }

    /// One page of the commit history, newest first.
    func history(skip: Int, limit: Int) async throws -> [GitCommitInfo] {
        try await engine.log(at: files.rootDirectory, skip: skip, limit: limit)
    }

    /// Files changed by a commit.
    func changes(in commit: GitCommitInfo) async throws -> [GitCommitChange] {
        try await engine.changes(inCommit: commit.id, at: files.rootDirectory)
    }

    /// Called after a file was saved in an editor.
    func fileWasModified() async {
        contentVersion += 1
        await refresh()
    }

    // MARK: - Git operations

    func clone() async {
        await run(.cloning) {
            try self.workspace.prepareForClone(self.repositoryID)
            do {
                try await self.engine.clone(
                    remoteURL: self.configuration.remoteURL,
                    to: self.files.rootDirectory,
                    options: try await self.makeRemoteOptions()
                )
            } catch {
                try? self.workspace.removeWorkingCopy(for: self.repositoryID)
                throw error
            }
            self.notice = L10n.tr("notice.cloned")
        }
    }

    func pull() async {
        await run(.pulling) {
            let result = try await self.engine.pull(
                at: self.files.rootDirectory, author: self.configuration.signature, options: try await self.makeRemoteOptions()
            )
            switch result {
            case .upToDate: self.notice = L10n.tr("notice.upToDate")
            case let .fastForwarded(commit): self.notice = L10n.tr("notice.fastForwarded", commit.shortID)
            case .merged: self.notice = L10n.tr("notice.merged")
            }
        }
    }

    func push() async {
        await run(.pushing) {
            try await self.engine.push(at: self.files.rootDirectory, options: try await self.makeRemoteOptions())
            self.notice = L10n.tr("notice.pushed", self.info?.branch ?? "")
        }
    }

    /// Forced clone: replaces the working copy with a fresh clone of the
    /// remote, discarding all local changes and commits that were not pushed.
    ///
    /// The new clone is made in a temporary directory first; the current
    /// working copy is only replaced when the clone succeeded, so a failing
    /// network connection never leaves the user without files.
    func forceClone() async {
        await run(.cloning) {
            let temporary = try self.workspace.prepareTemporaryClone(for: self.repositoryID)
            do {
                try await self.engine.clone(
                    remoteURL: self.configuration.remoteURL, to: temporary, options: try await self.makeRemoteOptions()
                )
            } catch {
                try? FileManager.default.removeItem(at: temporary)
                throw error
            }
            try self.workspace.replaceWorkingCopy(of: self.repositoryID, with: temporary)
            self.notice = L10n.tr("notice.recloned")
        }
    }

    /// Delivers the passphrase the user entered.
    func providePassphrase(_ passphrase: String) {
        let continuation = passphraseContinuation
        passphraseContinuation = nil
        passphraseRequest = nil
        continuation?.resume(returning: passphrase)
    }

    /// The user declined to enter the passphrase; the operation is cancelled.
    func cancelPassphraseRequest() {
        let continuation = passphraseContinuation
        passphraseContinuation = nil
        passphraseRequest = nil
        continuation?.resume(throwing: CancellationError())
    }

    /// `git add` for the given paths.
    func stage(_ paths: [String]) async {
        await run(.staging) {
            try await self.engine.add(paths: paths, at: self.files.rootDirectory)
            self.notice = L10n.tr("notice.staged")
        }
    }

    /// `git add -A`.
    func stageAll() async {
        await run(.staging) {
            try await self.engine.addAll(at: self.files.rootDirectory)
            self.notice = L10n.tr("notice.staged")
        }
    }

    /// Commits with `message`, optionally staging all changes first.
    /// - Returns: `true` when the commit was created.
    @discardableResult
    func commit(message: String, stageAllChanges: Bool) async -> Bool {
        await run(.committing) {
            if stageAllChanges {
                try await self.engine.addAll(at: self.files.rootDirectory)
            }
            let commit = try await self.engine.commit(
                message: message, author: self.configuration.signature, at: self.files.rootDirectory
            )
            self.notice = L10n.tr("notice.committed", commit.shortID)
        }
    }

    /// Forgets the trusted SSH host key, so the next connection trusts the
    /// key the server presents (after the user confirmed a legitimate change).
    func resetTrustedHostKey() {
        configuration.trustedHostKey = nil
        do {
            try store.upsert(configuration)
        } catch {
            present(error)
        }
    }

    // MARK: - Helpers

    /// Runs one operation at a time, presents errors and refreshes afterwards.
    @discardableResult
    private func run(_ operation: Operation, _ work: () async throws -> Void) async -> Bool {
        guard self.operation == nil else { return false }
        self.operation = operation
        transferProgress = nil
        defer {
            self.operation = nil
            transferProgress = nil
        }
        var succeeded = true
        do {
            try await work()
        } catch is CancellationError {
            succeeded = false // the user cancelled (passphrase prompt): no alert
        } catch {
            succeeded = false
            if case .invalidPrivateKey = error as? GitError {
                lastPassphraseWasWrong = askedForPassphrase
            } else {
                lastPassphraseWasWrong = false
            }
            present(error)
        }
        askedForPassphrase = false
        do {
            try storeFirstSeenHostKey()
        } catch {
            // An error of the operation itself takes precedence.
            if alert == nil { present(error) }
        }
        contentVersion += 1
        await refresh()
        return succeeded
    }

    private func present(_ error: Error) {
        let presentation = ErrorPresentation(error)
        alert = AlertContent(
            title: presentation.title,
            message: presentation.message,
            offersHostKeyReset: presentation.isHostKeyMismatch
        )
    }

    /// Builds credentials and callbacks for a network operation.
    private func makeRemoteOptions() async throws -> GitRemoteOptions {
        let credentials: GitCredentials
        switch configuration.authentication {
        case .none:
            credentials = .none
        case .password:
            credentials = .userPassword(
                username: configuration.username,
                password: try self.credentials.secret(.password, for: repositoryID) ?? ""
            )
        case .sshKey:
            guard let key = try self.credentials.secret(.privateKey, for: repositoryID) else {
                throw SessionError.missingPrivateKey
            }
            credentials = .sshKey(
                username: configuration.username,
                privateKey: key,
                publicKey: nil,
                passphrase: try await passphrase(for: key)
            )
        }

        // Trust on first use: the first host key is accepted and remembered,
        // later connections must present the same key.
        let recorder = HostKeyRecorder()
        hostKeyRecorder = recorder
        let trustedHost = configuration.trustedHostKey?.host
        let trustedFingerprint = configuration.trustedHostKey?.fingerprint
        let relay = ProgressRelay { [weak self] progress in self?.transferProgress = progress }

        return GitRemoteOptions(
            credentials: credentials,
            hostKeyValidator: { host, fingerprint in
                recorder.record(host: host, fingerprint: fingerprint)
                guard let trustedHost, trustedHost == host else { return true }
                return trustedFingerprint == fingerprint
            },
            progress: { progress in relay.send(progress) }
        )
    }

    /// The passphrase of `key`: from the Keychain when the user chose to save
    /// it, otherwise asked for (only when the key actually is encrypted).
    private func passphrase(for key: String) async throws -> String? {
        if configuration.savesPassphrase,
           let stored = try credentials.secret(.passphrase, for: repositoryID), !stored.isEmpty {
            return stored
        }
        guard SSHKeyInspector.inspect(key)?.isEncrypted == true else { return nil }
        askedForPassphrase = true
        let isRetry = lastPassphraseWasWrong
        lastPassphraseWasWrong = false
        return try await withCheckedThrowingContinuation { continuation in
            passphraseContinuation = continuation
            passphraseRequest = PassphraseRequest(isRetry: isRetry)
        }
    }

    /// Remembers the host key seen during the operation when the host has no
    /// trusted key yet (trust on first use).
    /// - Throws: when the configuration could not be saved. The key is then
    ///   not remembered, and the next connection trusts whatever key it sees.
    private func storeFirstSeenHostKey() throws {
        defer { hostKeyRecorder = nil }
        guard let seen = hostKeyRecorder?.seen else { return }
        if configuration.trustedHostKey?.host != seen.host {
            configuration.trustedHostKey = .init(host: seen.host, fingerprint: seen.fingerprint)
            try store.upsert(configuration)
        }
    }
}

/// Errors raised by the session itself (not by git).
enum SessionError: Error {
    case missingPrivateKey
}

// MARK: - Thread-safe helpers used from libgit2 callbacks

/// Remembers the host key presented by the server during an operation.
nonisolated final class HostKeyRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var value: (host: String, fingerprint: String)?

    var seen: (host: String, fingerprint: String)? {
        lock.withLock { value }
    }

    func record(host: String, fingerprint: String) {
        lock.withLock { value = (host, fingerprint) }
    }
}

/// Forwards transfer progress to the main actor, throttled to whole percents
/// so the UI is not flooded with updates.
nonisolated final class ProgressRelay: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPercent = -1
    private let handler: @MainActor (GitTransferProgress) -> Void

    init(handler: @escaping @MainActor (GitTransferProgress) -> Void) {
        self.handler = handler
    }

    func send(_ progress: GitTransferProgress) {
        let percent = Int(progress.fractionCompleted * 100)
        let shouldSend = lock.withLock {
            guard percent != lastPercent else { return false }
            lastPercent = percent
            return true
        }
        guard shouldSend else { return }
        let handler = handler
        Task { @MainActor in handler(progress) }
    }
}
