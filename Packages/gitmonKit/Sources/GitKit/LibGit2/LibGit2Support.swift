//
//  LibGit2Support.swift
//  GitKit
//
//  Small helpers that make the libgit2 C API less error prone to use from
//  Swift: one-time library initialisation, error conversion, resource
//  scoping and string array marshalling.
//

import Foundation
import Clibgit2

/// Process wide libgit2 initialisation.
enum LibGit2Runtime {
    /// Evaluated lazily and exactly once (Swift globals are thread-safe).
    private static let initialized: Bool = {
        git_libgit2_init()
        return true
    }()

    /// Makes sure `git_libgit2_init` has been called.
    static func ensureInitialized() {
        _ = initialized
    }
}

extension GitError {
    /// Builds an error from the last libgit2 error of the current thread.
    static func lastError(code: Int32) -> GitError {
        if code == GIT_ECONFLICT.rawValue {
            return .localChangesWouldBeOverwritten
        }
        if code == GIT_EAUTH.rawValue {
            return .authenticationFailed
        }
        let message: String
        var errorClass: Int32 = 0
        if let error = git_error_last(), let text = error.pointee.message {
            message = String(cString: text)
            errorClass = error.pointee.klass
        } else {
            message = "Unknown error"
        }
        // libssh2: "Unable to extract public key from private key file:
        // Wrong passphrase or invalid/unrecognized private key file format".
        if message.localizedCaseInsensitiveContains("private key") {
            return .invalidPrivateKey(detail: message)
        }
        let transportClasses: Set<Int32> = Set([GIT_ERROR_NET, GIT_ERROR_SSL, GIT_ERROR_SSH, GIT_ERROR_HTTP].map { Int32($0.rawValue) })
        if let failure = NetworkFailure.classify(message: message, isTransportError: transportClasses.contains(errorClass)) {
            return .network(failure, detail: message)
        }
        return .libgit2(code: code, message: message)
    }
}

/// Throws a ``GitError`` when `code` is a libgit2 error code (< 0).
@discardableResult
func check(_ code: Int32) throws(GitError) -> Int32 {
    guard code >= 0 else { throw GitError.lastError(code: code) }
    return code
}

/// Calls a libgit2 constructor that returns an object through an out
/// parameter, throwing when it fails.
func make(_ constructor: (UnsafeMutablePointer<OpaquePointer?>) -> Int32) throws(GitError) -> OpaquePointer {
    var pointer: OpaquePointer?
    try check(constructor(&pointer))
    guard let pointer else { throw GitError.libgit2(code: -1, message: "libgit2 returned no object") }
    return pointer
}

/// Passes `strings` as a `git_strarray` to `body`. The C strings are freed
/// when `body` returns.
func withStringArray<T>(_ strings: [String], _ body: (UnsafeMutablePointer<git_strarray>) throws -> T) rethrows -> T {
    var cStrings: [UnsafeMutablePointer<CChar>?] = strings.map { strdup($0) }
    defer { cStrings.forEach { free($0) } }
    return try cStrings.withUnsafeMutableBufferPointer { buffer in
        var array = git_strarray(strings: buffer.baseAddress, count: buffer.count)
        return try body(&array)
    }
}

/// Converts a `git_oid` to its 40 character hexadecimal representation.
func hexString(of oid: UnsafePointer<git_oid>) -> String {
    // GIT_OID_MAX_HEXSIZE + 1 for the terminating NUL.
    var buffer = [CChar](repeating: 0, count: 72)
    git_oid_tostr(&buffer, buffer.count, oid)
    let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
    return String(decoding: bytes, as: UTF8.self)
}

/// Creates a ``GitCommitInfo`` from a `git_commit`.
func commitInfo(from commit: OpaquePointer) -> GitCommitInfo {
    let id = git_commit_id(commit).map(hexString(of:)) ?? ""
    let message = git_commit_message(commit).map { String(cString: $0) } ?? ""
    let summary = git_commit_summary(commit).map { String(cString: $0) } ?? ""
    let author = git_commit_author(commit)?.pointee
    let parentIDs = (0..<git_commit_parentcount(commit)).compactMap { index in
        git_commit_parent_id(commit, index).map(hexString(of:))
    }
    return GitCommitInfo(
        id: id,
        summary: summary,
        message: message,
        authorName: author?.name.map { String(cString: $0) } ?? "",
        authorEmail: author?.email.map { String(cString: $0) } ?? "",
        date: Date(timeIntervalSince1970: TimeInterval(author?.when.time ?? 0)),
        parentIDs: parentIDs
    )
}
