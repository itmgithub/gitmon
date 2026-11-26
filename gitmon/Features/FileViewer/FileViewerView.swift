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
/// The toggle remembers the last choice (separately for markdown and media).
struct FileViewerView: View {
    let session: RepositorySession
    let path: String
    let initialMode: FileViewMode

    @State private var content: LoadedContent?
    @State private var mode: FileViewMode
    /// Last raw/preview choice for markdown files (preview by default).
    @AppStorage("markdownPrefersPreview") private var markdownPrefersPreview = true
    /// Last raw/preview choice for images and PDF (preview by default).
    @AppStorage("mediaPrefersPreview") private var mediaPrefersPreview = true
    @State private var editRequest: EditRequest?
    @State private var loadError: String?

    init(session: RepositorySession, path: String, initialMode: FileViewMode) {
        self.session = session
        self.path = path
        self.initialMode = initialMode
        _mode = State(initialValue: initialMode)
    }

    /// The file data together with its classification.
    struct LoadedContent {
        let data: Data
        let kind: FileContentKind
        let text: String?
    }

    var body: some View {
        Group {
            if let content {
                contentView(content)
            } else if let loadError {
                ContentUnavailableView(L10n.tr("viewer.error"), systemImage: "exclamationmark.triangle", description: Text(loadError))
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
        .task(id: session.contentVersion) { await load() }
        .onChange(of: mode) { _, newMode in
            guard newMode != .automatic else { return }
            switch content?.kind {
            case .markdown: markdownPrefersPreview = newMode == .preview
            case .media: mediaPrefersPreview = newMode == .preview
            default: break
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func contentView(_ content: LoadedContent) -> some View {
        switch content.kind {
        case let .media(format) where mode == .preview:
            MediaPreview(data: content.data, format: format)
        case .media, .binary:
            HexView(data: content.data)
        case .markdown where mode == .preview:
            MarkdownPreview(document: MarkdownDocument(parsing: content.text ?? ""))
        case .markdown, .text:
            TextContentView(text: content.text ?? "")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if content.map({ Self.hasPreview($0.kind) }) == true {
            ToolbarItem(placement: .principal) {
                Picker(L10n.tr("markdown.choice.title"), selection: $mode) {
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

    /// Kinds that offer the Raw/Preview toggle.
    private static func hasPreview(_ kind: FileContentKind) -> Bool {
        switch kind {
        case .markdown, .media: true
        case .text, .binary: false
        }
    }

    // MARK: - Loading

    private func load() async {
        do {
            let data = try await session.files.read(path)
            let kind = FileContentClassifier.classify(data, fileName: path)
            let text = kind.textEncoding.flatMap { FileContentClassifier.decode(data, encoding: $0) }
            content = LoadedContent(data: data, kind: kind, text: text)
            if mode == .automatic {
                switch kind {
                case .markdown: mode = markdownPrefersPreview ? .preview : .raw
                case .media: mode = mediaPrefersPreview ? .preview : .raw
                default: break
                }
            }
        } catch {
            loadError = error.localizedDescription
        }
    }
}

/// Selectable, monospaced, read-only text. Uses ``LargeTextView`` so that
/// files of many megabytes are shown completely and scroll smoothly.
struct TextContentView: View {
    let text: String

    var body: some View {
        LargeTextView(initialText: text, isEditable: false)
            .id(text.hashValue) // new text (after a pull or save) → new view
    }
}
