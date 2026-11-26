//
//  Workspace.swift
//  gitmon
//

import Foundation

/// Knows where the working copies of repositories live on disk.
///
/// Every repository gets its own directory, named after its id, so renaming a
/// repository never moves files:
/// `Application Support/gitmon/WorkingCopies/<uuid>/`.
struct Workspace {

    let rootDirectory: URL

    /// The default location inside the app's Application Support directory.
    static var applicationSupport: Workspace {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Workspace(rootDirectory: base.appendingPathComponent("gitmon/WorkingCopies", isDirectory: true))
    }

    func workingCopyURL(for repositoryID: UUID) -> URL {
        rootDirectory.appendingPathComponent(repositoryID.uuidString, isDirectory: true)
    }

    /// `true` when the repository has been cloned.
    func hasWorkingCopy(for repositoryID: UUID) -> Bool {
        FileManager.default.fileExists(atPath: workingCopyURL(for: repositoryID).appendingPathComponent(".git").path)
    }

    /// Ensures the parent directory exists before a clone.
    func prepareForClone(_ repositoryID: UUID) throws {
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try removeWorkingCopy(for: repositoryID)
    }

    /// Location of a fresh clone that will replace the working copy (forced
    /// clone). Kept next to the working copy so the final move is cheap.
    func temporaryCloneURL(for repositoryID: UUID) -> URL {
        rootDirectory.appendingPathComponent("\(repositoryID.uuidString).reclone", isDirectory: true)
    }

    /// Removes leftovers of an earlier forced clone and returns its location.
    func prepareTemporaryClone(for repositoryID: UUID) throws -> URL {
        let url = temporaryCloneURL(for: repositoryID)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        return url
    }

    /// Replaces the working copy with the fresh clone at `cloneURL`.
    func replaceWorkingCopy(of repositoryID: UUID, with cloneURL: URL) throws {
        // Only the old working copy is removed here: `removeWorkingCopy`
        // would also delete `cloneURL` (the temporary clone location).
        let target = workingCopyURL(for: repositoryID)
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.moveItem(at: cloneURL, to: target)
    }

    /// Deletes the working copy, for example after a failed clone.
    func removeWorkingCopy(for repositoryID: UUID) throws {
        for url in [workingCopyURL(for: repositoryID), temporaryCloneURL(for: repositoryID)]
        where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
