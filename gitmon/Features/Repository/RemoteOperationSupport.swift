//
//  RemoteOperationSupport.swift
//  gitmon
//
//  Thread-safe helpers used from libgit2 callbacks.
//

import Foundation
import GitKit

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
