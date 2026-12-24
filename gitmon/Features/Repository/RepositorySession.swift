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

    let repositoryID: UUID
    let files: WorkingCopyFiles

    /// The saved configuration. Read from the store every time, so a change
    /// made elsewhere, such as in the repository list, applies right away.
    var configuration: RepositoryConfiguration { store.repository(with: repositoryID) ?? initialConfiguration }
    private(set) var info: GitRepositoryInfo?
    /// Git status per relative path.
    private(set) var statuses: [String: GitFileStatus] = [:]
    /// Local branches and those of the server as of the last fetch.
    private(set) var branches: [GitBranch] = []
    private(set) var hasWorkingCopy: Bool
    private(set) var operation: Operation?
    private(set) var transferProgress: GitTransferProgress?
    /// Incremented whenever files on disk may have changed, so directory
    /// listings know they have to reload.
    private(set) var contentVersion = 0

    /// Set while the app waits for the user to enter the SSH key passphrase.
    private(set) var passphraseRequest: PassphraseRequest?

    var alert: AlertContent?
    /// Short confirmation message ("Pushed to origin/main").
    var notice: String?

    @ObservationIgnored private let initialConfiguration: RepositoryConfiguration // for when it was deleted
    @ObservationIgnored let engine: GitEngine
    @ObservationIgnored let store: RepositoryStore
    @ObservationIgnored let credentials: CredentialStoring
    @ObservationIgnored let workspace: Workspace
    @ObservationIgnored var hostKeyRecorder: HostKeyRecorder?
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
        self.initialConfiguration = configuration
        self.engine = engine
        self.store = store
        self.credentials = credentials
        self.workspace = workspace
        self.files = WorkingCopyFiles(rootDirectory: workspace.workingCopyURL(for: configuration.id))
        self.hasWorkingCopy = workspace.hasWorkingCopy(for: configuration.id)
    }

    // MARK: - Loading

    /// Re-reads repository info, status and branches.
    func refresh() async {
        hasWorkingCopy = workspace.hasWorkingCopy(for: repositoryID)
        guard hasWorkingCopy else {
            info = nil
            statuses = [:]
            branches = []
            return
        }
        do {
            let directory = files.rootDirectory
            async let loadedInfo = engine.repositoryInfo(at: directory)
            async let loadedStatus = engine.status(at: directory)
            async let loadedBranches = engine.branches(at: directory)
            info = try await loadedInfo
            statuses = Dictionary(try await loadedStatus.map { ($0.path, $0) }, uniquingKeysWith: { $1 })
            branches = try await loadedBranches
        } catch {
            present(error)
        }
    }

    /// Called after a file was saved in an editor.
    func fileWasModified() async {
        contentVersion += 1
        await refresh()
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

    // MARK: - Helpers

    /// Runs one operation at a time, presents errors and refreshes afterwards.
    @discardableResult
    func run(_ operation: Operation, _ work: () async throws -> Void) async -> Bool {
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

    /// Lets the progress relay report progress; views can only read it.
    func updateTransferProgress(_ progress: GitTransferProgress) { transferProgress = progress }

    func present(_ error: Error) {
        let presentation = ErrorPresentation(error)
        alert = AlertContent(
            title: presentation.title,
            message: presentation.message,
            rejectedHostKey: presentation.rejectedHostKey
        )
    }

    /// The passphrase of `key`: from the Keychain when the user chose to save
    /// it, otherwise asked for (only when the key actually is encrypted).
    func passphrase(for key: String) async throws -> String? {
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
}
