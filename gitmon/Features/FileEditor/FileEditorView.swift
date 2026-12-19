//
//  FileEditorView.swift
//  gitmon
//

import SwiftUI

/// Edits a file as text or as hexadecimal bytes. Size limits, loading and
/// saving live in ``FileEditorModel``.
///
/// The text lives in a `UITextView` (see ``LargeTextView``), so even files of
/// many megabytes stay responsive. After saving, the session refreshes the git
/// status, so the file shows up as updated (**U**) in the file tree.
struct FileEditorView: View {

    typealias Mode = FileEditorModel.Mode

    @Environment(\.dismiss) private var dismiss
    @State private var model: FileEditorModel
    @State private var confirmsDiscard = false

    init(session: RepositorySession, path: String, mode: Mode) {
        _model = State(initialValue: FileEditorModel(session: session, path: path, mode: mode))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle((model.path as NSString).lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.tr("common.cancel")) {
                            if model.hasChanges { confirmsDiscard = true } else { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if model.isSaving {
                            ProgressView()
                        } else {
                            Button(L10n.tr("common.save")) {
                                Task { if await model.save() { dismiss() } }
                            }
                            .keyboardShortcut("s")
                            .disabled(!model.hasChanges)
                        }
                    }
                }
                .confirmationDialog(
                    L10n.tr("edit.discard.title"), isPresented: $confirmsDiscard, titleVisibility: .visible
                ) {
                    Button(L10n.tr("edit.discard"), role: .destructive) { dismiss() }
                }
                .alert(
                    L10n.tr("error.title"),
                    isPresented: Binding(
                        get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }
                    )
                ) {
                    Button(L10n.tr("common.ok"), role: .cancel) {}
                } message: {
                    Text(model.errorMessage ?? "")
                }
        }
        .interactiveDismissDisabled(model.hasChanges)
        .task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case let .confirmLargeFile(size):
            ContentUnavailableView {
                Label(L10n.tr("edit.large.title"), systemImage: "exclamationmark.triangle")
            } description: {
                Text(L10n.tr("edit.large.message", size.localizedByteCount))
            } actions: {
                Button(L10n.tr("edit.large.open")) {
                    Task { await model.load(confirmedLargeFile: true) }
                }
                .buttonStyle(.borderedProminent)
            }
        case let .unavailable(message):
            ContentUnavailableView(
                L10n.tr("edit.unavailable"), systemImage: "doc.badge.ellipsis", description: Text(message)
            )
        case let .editing(initialText):
            VStack(spacing: 0) {
                LargeTextView(
                    initialText: initialText, keyboard: model.mode == .hex ? .hex : .text, controller: model.controller
                )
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
        switch model.mode {
        case .text: L10n.tr("edit.footer.text", model.encoding.description)
        case .hex: L10n.tr("edit.footer.hex")
        }
    }
}

#Preview("Text") {
    FileEditorView(session: PreviewData.session(), path: PreviewData.markdownPath, mode: .text)
}

#Preview("Hex") {
    FileEditorView(session: PreviewData.session(), path: "logo.bin", mode: .hex)
}
