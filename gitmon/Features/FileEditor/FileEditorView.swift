//
//  FileEditorView.swift
//  gitmon
//

import SwiftUI
import ContentKit

/// Edits a file as text or as hexadecimal bytes.
///
/// * Text has no hard size limit. Files above ``largeTextWarningSize`` show
///   a warning first (editing may be slow and use a lot of memory); the user
///   can still open them.
/// * Hex editing is limited to ``hexEditLimit``: the hex text is about three
///   times the file size. Larger files show a "too large" warning.
///
/// The text lives in a `UITextView` (see ``LargeTextView``), so even files of
/// many megabytes stay responsive. After saving, the session refreshes the git
/// status, so the file shows up as updated (**U**) in the file tree.
struct FileEditorView: View {

    enum Mode: String {
        case text
        case hex
    }

    /// Maximum file size for hex editing: 2 MB (decimal megabytes, as iOS
    /// shows file sizes, so the message reads "2 MB" and not "2,1 MB").
    static let hexEditLimit = 2_000_000

    /// Text files above this size (25 MB) show a warning before opening.
    static let largeTextWarningSize = 25_000_000

    let session: RepositorySession
    let path: String
    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .loading
    @State private var controller = LargeTextController()
    @State private var encoding: String.Encoding = .utf8
    @State private var errorMessage: String?
    @State private var confirmsDiscard = false
    @State private var isSaving = false

    private enum Phase: Equatable {
        case loading
        /// A large text file: ask before opening it.
        case confirmLargeFile(size: Int)
        case editing(initialText: String)
        case unavailable(String)
    }

    private var isEditing: Bool {
        if case .editing = phase { return true }
        return false
    }

    private var hasChanges: Bool { isEditing && controller.hasChanges }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle((path as NSString).lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.tr("common.cancel")) {
                            if hasChanges { confirmsDiscard = true } else { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Button(L10n.tr("common.save")) { Task { await save() } }
                                .disabled(!hasChanges)
                        }
                    }
                }
                .confirmationDialog(L10n.tr("edit.discard.title"), isPresented: $confirmsDiscard, titleVisibility: .visible) {
                    Button(L10n.tr("edit.discard"), role: .destructive) { dismiss() }
                }
                .alert(
                    L10n.tr("error.title"),
                    isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
                ) {
                    Button(L10n.tr("common.ok"), role: .cancel) {}
                } message: {
                    Text(errorMessage ?? "")
                }
        }
        .interactiveDismissDisabled(hasChanges)
        .task { await load(confirmedLargeFile: false) }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView()
        case let .confirmLargeFile(size):
            ContentUnavailableView {
                Label(L10n.tr("edit.large.title"), systemImage: "exclamationmark.triangle")
            } description: {
                Text(L10n.tr("edit.large.message", size.localizedByteCount))
            } actions: {
                Button(L10n.tr("edit.large.open")) {
                    phase = .loading
                    Task { await load(confirmedLargeFile: true) }
                }
                .buttonStyle(.borderedProminent)
            }
        case let .unavailable(message):
            ContentUnavailableView(L10n.tr("edit.unavailable"), systemImage: "doc.badge.ellipsis", description: Text(message))
        case let .editing(initialText):
            VStack(spacing: 0) {
                LargeTextView(initialText: initialText, keyboard: mode == .hex ? .hex : .text, controller: controller)
                Divider()
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
        }
    }

    private var footer: String {
        switch mode {
        case .text: L10n.tr("edit.footer.text", encoding.description)
        case .hex: L10n.tr("edit.footer.hex")
        }
    }

    // MARK: - Loading & saving

    private func load(confirmedLargeFile: Bool) async {
        let url = session.files.url(for: path)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

        // Check the size before reading, so huge files are never loaded in vain.
        switch mode {
        case .hex where size > Self.hexEditLimit:
            phase = .unavailable(L10n.tr("edit.tooLarge", size.localizedByteCount, Self.hexEditLimit.localizedByteCount))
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
            // Decoding / formatting megabytes is done off the main thread.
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
            phase = .unavailable(error.localizedDescription)
        }
    }

    private func save() async {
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
            dismiss()
        } catch {
            errorMessage = ErrorPresentation(error).message
        }
    }
}
