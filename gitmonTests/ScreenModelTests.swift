//
//  ScreenModelTests.swift
//  gitmonTests
//

import Foundation
import Testing
import GitKit
@testable import gitmon

/// The view models of the history, the file viewer and the editor.
@Suite("Screen models")
struct ScreenModelTests {

    private let repository = RepositoryConfiguration.https()
    private let app: TestApp
    private let session: RepositorySession

    init() throws {
        app = TestApp([repository])
        try app.makeWorkingCopy(of: repository, readme: "# Title")
        session = app.dependencies.session(for: repository)
    }

    // MARK: - History

    @Test func loadsHistoryInPages() async throws {
        app.engine.with { $0.commits = (0..<LogModel.pageSize + 1).map { .sample($0) } }
        let log = LogModel(session: session)
        await log.reload()
        #expect(log.commits.count == LogModel.pageSize)
        #expect(log.hasMore)
        await log.loadMore(after: log.commits[0]) // not the last one: nothing to do
        #expect(log.commits.count == LogModel.pageSize)
        await log.loadMore(after: try #require(log.commits.last))
        #expect(log.commits.count == LogModel.pageSize + 1)
        #expect(!log.hasMore)
        #expect(app.engine.calls == ["log 0", "log \(LogModel.pageSize)"])
    }

    // MARK: - File list

    @Test func createsFilesAndFolders() {
        let browser = FileBrowserModel(session: session, path: "")
        #expect(browser.createItem(.file, named: "new.txt") == "new.txt")
        #expect(browser.createItem(.folder, named: "docs") == nil)
        #expect(browser.errorMessage == nil)
        browser.reload()
        #expect(browser.entries.map(\.name) == ["docs", "new.txt", "README.md"])
        #expect(browser.createItem(.file, named: "new.txt") == nil)
        #expect(browser.errorMessage == L10n.tr("error.file.exists", "new.txt"))
    }

    @Test func explainsAFailedImport() {
        let browser = FileBrowserModel(session: session, path: "")
        browser.importItems(.failure(CocoaError(.fileReadNoPermission)))
        #expect(browser.errorMessage != nil)
        #expect(session.notice == nil)
    }

    // MARK: - Viewer

    @Test func remembersRawOrPreview() async throws {
        let suite = "gitmonTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = FileViewerModel(session: session, path: "README.md", initialMode: .automatic, defaults: defaults)
        await first.load()
        #expect(first.hasPreview)
        #expect(first.mode == .preview)
        first.mode = .raw
        let second = FileViewerModel(session: session, path: "README.md", initialMode: .automatic, defaults: defaults)
        await second.load()
        #expect(second.mode == .raw)
    }

    @Test func viewerExplainsAMissingFile() async {
        let viewer = FileViewerModel(session: session, path: "gone.txt", initialMode: .automatic)
        await viewer.load()
        #expect(viewer.content == nil)
        #expect(viewer.loadError != nil)
    }

    // MARK: - Editor

    @Test func editorKeepsTheEncoding() async throws {
        try session.files.write(Data([0x63, 0x61, 0x66, 0xE9]), to: "latin.txt") // "café" in Windows-1252
        let editor = FileEditorModel(session: session, path: "latin.txt", mode: .text)
        await editor.load()
        #expect(editor.phase == .editing(initialText: "café"))
        #expect(editor.encoding == .windowsCP1252)
    }

    @Test func editorRefusesBinaryAsText() async throws {
        try session.files.write(Data([0, 1, 2]), to: "data.bin")
        let editor = FileEditorModel(session: session, path: "data.bin", mode: .text)
        await editor.load()
        #expect(editor.phase == .unavailable(L10n.tr("edit.notText")))
    }

    @Test func editorGuardsAgainstLargeFiles() async throws {
        /// A sparse file: takes no space on disk.
        func makeFile(_ name: String, size: Int) throws {
            let path = try session.files.createFile(named: name, in: "")
            let handle = try FileHandle(forWritingTo: session.files.url(for: path))
            try handle.truncate(atOffset: UInt64(size))
            try handle.close()
        }
        let hexSize = FileEditorModel.hexEditLimit + 1, textSize = FileEditorModel.largeTextWarningSize + 1
        try makeFile("hex", size: hexSize)
        try makeFile("text", size: textSize)
        let hex = FileEditorModel(session: session, path: "hex", mode: .hex)
        await hex.load()
        guard case .unavailable = hex.phase else { Issue.record("opened \(hexSize) bytes as hex"); return }
        let text = FileEditorModel(session: session, path: "text", mode: .text)
        await text.load()
        #expect(text.phase == .confirmLargeFile(size: textSize))
    }
}
