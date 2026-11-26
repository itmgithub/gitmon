//
//  WorkingCopyFiles.swift
//  gitmon
//

import Foundation

/// A file or directory inside a working copy.
struct FileEntry: Identifiable, Hashable {
    let name: String
    /// Path relative to the working copy root, `/` separated, no leading slash.
    let relativePath: String
    let isDirectory: Bool
    /// File size in bytes (nil for directories).
    let size: Int?

    var id: String { relativePath }
}

/// File system access scoped to one working copy.
struct WorkingCopyFiles {

    let rootDirectory: URL

    /// Absolute URL for a relative path.
    func url(for relativePath: String) -> URL {
        relativePath.isEmpty ? rootDirectory : rootDirectory.appendingPathComponent(relativePath)
    }

    /// The direct children of a directory: folders first, then files, both
    /// sorted like the Files app. The `.git` directory is hidden.
    func entries(in relativePath: String) -> [FileEntry] {
        let directory = url(for: relativePath)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []

        return urls
            .filter { $0.lastPathComponent != ".git" }
            .map { url in
                let values = try? url.resourceValues(forKeys: Set(keys))
                let isDirectory = values?.isDirectory ?? false
                let name = url.lastPathComponent
                return FileEntry(
                    name: name,
                    relativePath: relativePath.isEmpty ? name : "\(relativePath)/\(name)",
                    isDirectory: isDirectory,
                    size: isDirectory ? nil : values?.fileSize
                )
            }
            .sorted { lhs, rhs in
                if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    /// Reads a file off the main thread.
    func read(_ relativePath: String) async throws -> Data {
        let url = url(for: relativePath)
        return try await Task.detached(priority: .userInitiated) {
            try Data(contentsOf: url)
        }.value
    }

    /// Errors when creating or importing files.
    enum FileOperationError: Error, Equatable {
        /// Empty, contains `/`, is `.` / `..` or is git's own `.git`.
        case invalidName
        case alreadyExists(String)
    }

    /// Creates an empty file in `directory`.
    /// - Returns: The relative path of the new file.
    @discardableResult
    func createFile(named name: String, in directory: String) throws -> String {
        let path = try newPath(for: name, in: directory)
        guard FileManager.default.createFile(atPath: url(for: path).path, contents: Data()) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return path
    }

    /// Creates a folder in `directory`.
    /// - Returns: The relative path of the new folder.
    @discardableResult
    func createDirectory(named name: String, in directory: String) throws -> String {
        let path = try newPath(for: name, in: directory)
        try FileManager.default.createDirectory(at: url(for: path), withIntermediateDirectories: false)
        return path
    }

    /// Copies a file or folder picked in the Files app into `directory`.
    ///
    /// An existing item with the same name is never overwritten: the copy
    /// gets a numbered name instead ("photo 2.jpg").
    /// - Returns: The relative path of the copy.
    @discardableResult
    func importItem(from source: URL, into directory: String) throws -> String {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }

        let name = uniqueName(for: source.lastPathComponent, in: directory)
        let path = relativePath(name, in: directory)
        // Coordinated read, so files that live in iCloud Drive are downloaded first.
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readableURL in
            do {
                try FileManager.default.copyItem(at: readableURL, to: url(for: path))
            } catch {
                copyError = error
            }
        }
        if let error = coordinationError ?? copyError { throw error }
        return path
    }

    // MARK: - Names

    /// Validates `name` and returns its relative path in `directory`.
    private func newPath(for name: String, in directory: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), trimmed != ".", trimmed != "..", trimmed != ".git" else {
            throw FileOperationError.invalidName
        }
        let path = relativePath(trimmed, in: directory)
        guard !FileManager.default.fileExists(atPath: url(for: path).path) else {
            throw FileOperationError.alreadyExists(trimmed)
        }
        return path
    }

    private func relativePath(_ name: String, in directory: String) -> String {
        directory.isEmpty ? name : "\(directory)/\(name)"
    }

    /// `name`, or `name 2`, `name 3`… when it is already taken.
    private func uniqueName(for name: String, in directory: String) -> String {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = name
        var number = 2
        while FileManager.default.fileExists(atPath: url(for: relativePath(candidate, in: directory)).path)
            || candidate == ".git" {
            candidate = ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
            number += 1
        }
        return candidate
    }

    /// Atomically replaces the contents of a file.
    func write(_ data: Data, to relativePath: String) throws {
        try data.write(to: url(for: relativePath), options: .atomic)
    }
}
