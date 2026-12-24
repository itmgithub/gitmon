//
//  FileViewerView.swift
//  gitmon
//

import SwiftUI
import ContentKit

/// Shows a file: readable text as text and other binary data as hex dump.
/// Markdown, images and PDF have a Raw/Preview toggle in the navigation bar:
///
/// * markdown: source text / rendered document
/// * images, PDF: hex dump / the image or document itself
///
/// Source code gets colors when syntax highlighting is on in the settings.
///
/// The toggle remembers the last choice (separately for markdown and media).
struct FileViewerView: View {
    let session: RepositorySession

    @State private var model: FileViewerModel
    @State private var editRequest: EditRequest?
    @AppStorage(SyntaxHighlighting.defaultsKey) private var highlightsSyntax = false

    /// Whatever makes it necessary to read the file or color it again.
    private struct LoadTrigger: Equatable {
        let contentVersion: Int
        let highlightsSyntax: Bool
    }

    init(session: RepositorySession, path: String, initialMode: FileViewMode) {
        self.session = session
        _model = State(initialValue: FileViewerModel(session: session, path: path, initialMode: initialMode))
    }

    private var path: String { model.path }

    var body: some View {
        Group {
            if let content = model.content {
                contentView(content)
            } else if let loadError = model.loadError {
                ContentUnavailableView(
                    L10n.tr("viewer.error"), systemImage: "exclamationmark.triangle", description: Text(loadError)
                )
            } else {
                ProgressView()
            }
        }
        .navigationTitle((path as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $editRequest) { request in
            FileEditorView(session: session, path: request.path, mode: request.mode)
        }
        .task(id: LoadTrigger(contentVersion: session.contentVersion, highlightsSyntax: highlightsSyntax)) {
            await model.load()
            await model.updateHighlights(enabled: highlightsSyntax)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func contentView(_ content: FileViewerModel.LoadedContent) -> some View {
        switch content.kind {
        case let .media(format) where model.mode == .preview:
            MediaPreview(data: content.data, format: format)
        case .media, .binary:
            HexView(data: content.data)
        case .markdown where model.mode == .preview:
            MarkdownPreview(document: MarkdownDocument(parsing: content.text ?? ""))
        case .markdown, .text:
            TextContentView(text: content.text ?? "", highlights: content.highlights)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.hasPreview {
            ToolbarItem(placement: .principal) {
                Picker(L10n.tr("markdown.choice.title"), selection: $model.mode) {
                    Text(L10n.tr("markdown.raw")).tag(FileViewMode.raw)
                    Text(L10n.tr("markdown.preview")).tag(FileViewMode.preview)
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    editRequest = EditRequest(path: path, mode: .text)
                } label: {
                    Label(L10n.tr("edit.asText"), systemImage: "character.cursor.ibeam")
                }
                Button {
                    editRequest = EditRequest(path: path, mode: .hex)
                } label: {
                    Label(L10n.tr("edit.asHex"), systemImage: "number.square")
                }
            } label: {
                Label(L10n.tr("common.edit"), systemImage: "square.and.pencil")
            }
        }
    }
}

/// Selectable, monospaced, read-only text. Uses ``LargeTextView`` so that
/// files of many megabytes are shown completely and scroll smoothly.
struct TextContentView: View {
    let text: String
    var highlights: [SyntaxToken] = []

    var body: some View {
        LargeTextView(initialText: text, isEditable: false, highlights: highlights)
            .id(text.hashValue) // new text (after a pull or save) → new view
    }
}

#Preview("Markdown") {
    NavigationStack {
        FileViewerView(session: PreviewData.session(), path: PreviewData.markdownPath, initialMode: .automatic)
    }
}

#Preview("Binary") {
    NavigationStack {
        FileViewerView(session: PreviewData.session(), path: "logo.bin", initialMode: .automatic)
    }
}
