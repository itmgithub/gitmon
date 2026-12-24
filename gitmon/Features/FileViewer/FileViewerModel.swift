//
//  FileViewerModel.swift
//  gitmon
//

import Foundation
import Observation
import ContentKit

/// Loads and classifies the file shown by ``FileViewerView`` and keeps its
/// Raw/Preview choice.
///
/// The last choice is remembered in `UserDefaults`, separately for markdown
/// and for media (images, PDF). Both default to preview.
@Observable
final class FileViewerModel {

    /// The file data together with its classification.
    struct LoadedContent {
        let data: Data
        let kind: FileContentKind
        let text: String?
        /// The parts of ``text`` with their own color; empty when syntax
        /// highlighting is off or not possible.
        var highlights: [SyntaxToken] = []
    }

    /// `UserDefaults` key of the last choice for markdown files.
    static let markdownPreferenceKey = "markdownPrefersPreview"
    /// `UserDefaults` key of the last choice for images and PDF.
    static let mediaPreferenceKey = "mediaPrefersPreview"

    let path: String
    private(set) var content: LoadedContent?
    private(set) var loadError: String?

    /// Raw or preview. A choice made by the user is remembered for files of
    /// the same kind.
    var mode: FileViewMode {
        didSet { rememberChoice() }
    }

    @ObservationIgnored private let session: RepositorySession
    @ObservationIgnored private let defaults: UserDefaults

    init(session: RepositorySession, path: String, initialMode: FileViewMode, defaults: UserDefaults = .standard) {
        self.session = session
        self.path = path
        self.mode = initialMode
        self.defaults = defaults
    }

    // MARK: - Derived state

    /// The file offers the Raw/Preview toggle (markdown, images, PDF).
    var hasPreview: Bool {
        switch content?.kind {
        case .markdown, .media: true
        case .text, .binary, nil: false
        }
    }

    // MARK: - Loading

    /// (Re)reads the file, for example after a pull or a save.
    func load() async {
        do {
            let data = try await session.files.read(path)
            let kind = FileContentClassifier.classify(data, fileName: path)
            let text = kind.textEncoding.flatMap { FileContentClassifier.decode(data, encoding: $0) }
            // The same text keeps its colors, so they do not flash on a refresh.
            let highlights = text == content?.text ? content?.highlights ?? [] : []
            content = LoadedContent(data: data, kind: kind, text: text, highlights: highlights)
            loadError = nil
            if mode == .automatic {
                switch kind {
                case .markdown: mode = prefersPreview(Self.markdownPreferenceKey) ? .preview : .raw
                case .media: mode = prefersPreview(Self.mediaPreferenceKey) ? .preview : .raw
                default: break
                }
            }
        } catch {
            loadError = ErrorPresentation(error).message
        }
    }

    /// Colors the text of the loaded file, or removes the colors.
    func updateHighlights(enabled: Bool) async {
        guard let text = content?.text else { return }
        let highlights = enabled ? await SyntaxHighlighting.tokens(in: text, fileName: path) : []
        // The file or the setting can have changed in the meantime.
        guard !Task.isCancelled, content?.text == text else { return }
        content?.highlights = highlights
    }

    // MARK: - Private

    private func prefersPreview(_ key: String) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }

    private func rememberChoice() {
        guard mode != .automatic else { return }
        switch content?.kind {
        case .markdown: defaults.set(mode == .preview, forKey: Self.markdownPreferenceKey)
        case .media: defaults.set(mode == .preview, forKey: Self.mediaPreferenceKey)
        default: break
        }
    }
}
