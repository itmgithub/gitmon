//
//  FileBrowserModel.swift
//  gitmon
//

import Foundation
import Observation

/// The contents of one directory of the working copy, shown by
/// ``FileBrowserList``, and the actions that add files to it.
@Observable
final class FileBrowserModel {

    /// What the "new item" prompt creates.
    enum NewItemKind {
        case file
        case folder
    }

    /// Directory relative to the working copy root ("" for the root).
    let path: String
    private(set) var entries: [FileEntry] = []
    /// A failed action, shown as an alert.
    var errorMessage: String?

    @ObservationIgnored private let session: RepositorySession

    init(session: RepositorySession, path: String) {
        self.session = session
        self.path = path
    }

    // MARK: - Loading

    /// Re-reads the directory, for example after a pull or a save.
    func reload() {
        entries = session.files.entries(in: path)
    }

    // MARK: - Adding files

    /// Creates an empty file or a folder in this directory.
    /// - Returns: the path of a new file, so the caller can open it in the
    ///   editor right away; `nil` for a folder or when creating failed.
    @discardableResult
    func createItem(_ kind: NewItemKind, named name: String) -> String? {
        defer { Task { await session.fileWasModified() } }
        do {
            switch kind {
            case .file:
                return try session.files.createFile(named: name, in: path)
            case .folder:
                try session.files.createDirectory(named: name, in: path)
                return nil
            }
        } catch {
            errorMessage = ErrorPresentation(error).message
            return nil
        }
    }

    /// Copies files picked in the Files app into this directory.
    func importItems(_ result: Result<[URL], Error>) {
        defer { Task { await session.fileWasModified() } }
        do {
            let urls = try result.get()
            guard !urls.isEmpty else { return }
            for url in urls {
                try session.files.importItem(from: url, into: path)
            }
            session.notice = L10n.tr("add.imported", urls.count)
        } catch {
            errorMessage = ErrorPresentation(error).message
        }
    }
}
