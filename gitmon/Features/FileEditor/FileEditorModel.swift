//
//  FileEditorModel.swift
//  gitmon
//

import Foundation
import Observation
import ContentKit

/// Loads, decodes and saves the file edited in ``FileEditorView``.
///
/// * Text has no hard size limit. Files above ``largeTextWarningSize`` ask
///   for confirmation first (editing may be slow and use a lot of memory).
/// * Hex editing is limited to ``hexEditLimit``: the hex text is about three
///   times the file size.
///
/// Decoding and encoding megabytes run off the main thread.
@Observable
final class FileEditorModel {

    /// How the file is edited.
    enum Mode: String {
        case text
        case hex
    }

    /// Where the editor is: loading, waiting for confirmation, editing or
    /// unable to edit the file.
    enum Phase: Equatable {
        case loading
        /// A large text file: ask before opening it.
        case confirmLargeFile(size: Int)
        case editing(initialText: String)
        case unavailable(String)
    }

    /// Maximum file size for hex editing: 2 MB (decimal megabytes, as iOS
    /// shows file sizes, so the message reads "2 MB" and not "2,1 MB").
    static let hexEditLimit = 2_000_000

    /// Text files above this size (25 MB) show a warning before opening.
    static let largeTextWarningSize = 25_000_000

    let path: String
    let mode: Mode
    /// Holds the edited text; read only when saving.
    let controller = LargeTextController()

    private(set) var phase: Phase = .loading
    /// Encoding of the text file; saving keeps it.
    private(set) var encoding: String.Encoding = .utf8
    private(set) var isSaving = false
    /// A failed save, shown as an alert.
    var errorMessage: String?

    @ObservationIgnored private let session: RepositorySession

    init(session: RepositorySession, path: String, mode: Mode) {
        self.session = session
        self.path = path
        self.mode = mode
    }

    // MARK: - Derived state

    var isEditing: Bool {
        if case .editing = phase { return true }
        return false
    }

    var hasChanges: Bool { isEditing && controller.hasChanges }

    // MARK: - Loading

    /// Reads the file. Large or unsuitable files end in
    /// ``Phase/confirmLargeFile(size:)`` or ``Phase/unavailable(_:)``.
    func load(confirmedLargeFile: Bool = false) async {
        phase = .loading
        let url = session.files.url(for: path)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

        // Check the size before reading, so huge files are never loaded in vain.
        switch mode {
        case .hex where size > Self.hexEditLimit:
            phase = .unavailable(
                L10n.tr("edit.tooLarge", size.localizedByteCount, Self.hexEditLimit.localizedByteCount)
            )
            return
        case .text where size > Self.largeTextWarningSize && !confirmedLargeFile:
            phase = .confirmLargeFile(size: size)
            return
        default:
            break
        }

        do {
            let data = try await session.files.read(path)
            let mode = mode
            let prepared: (text: String, encoding: String.Encoding)? = await Task.detached(priority: .userInitiated) {
                switch mode {
                case .text:
                    guard let detected = FileContentClassifier.textEncoding(of: data),
                          let decoded = FileContentClassifier.decode(data, encoding: detected) else { return nil }
                    return (decoded, detected)
                case .hex:
                    return (HexFormatter.editableText(for: data), .utf8)
                }
            }.value
            guard let prepared else {
                phase = .unavailable(L10n.tr("edit.notText"))
                return
            }
            encoding = prepared.encoding
            phase = .editing(initialText: prepared.text)
        } catch {
            phase = .unavailable(ErrorPresentation(error).message)
        }
    }

    // MARK: - Saving

    /// Writes the edited text and refreshes the git status.
    /// - Returns: `true` when the file was saved; otherwise ``errorMessage``
    ///   says why.
    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        let text = controller.text
        let mode = mode
        let encoding = encoding
        do {
            let data = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                switch mode {
                case .text:
                    // Keep the original encoding; fall back to UTF-8 for
                    // characters the original encoding cannot represent.
                    return text.data(using: encoding) ?? Data(text.utf8)
                case .hex:
                    return try HexFormatter.parse(text)
                }
            }.value
            try session.files.write(data, to: path)
            await session.fileWasModified()
            return true
        } catch {
            errorMessage = ErrorPresentation(error).message
            return false
        }
    }
}
