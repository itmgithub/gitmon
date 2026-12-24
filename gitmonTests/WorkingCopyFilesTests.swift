//
//  WorkingCopyFilesTests.swift
//  gitmonTests
//

import Foundation
import Testing
@testable import gitmon

/// Creating, importing and listing files in a working copy.
@Suite("Files in the working copy")
final class WorkingCopyFilesTests {

    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("gitmonTests-\(UUID().uuidString)")
    private let files: WorkingCopyFiles

    init() throws {
        files = WorkingCopyFiles(rootDirectory: directory.appendingPathComponent("copy"))
        try FileManager.default.createDirectory(at: files.url(for: ".git"), withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    @Test func listsFoldersFirstAndHidesGit() throws {
        for name in ["file10.txt", "file9.txt"] { try files.createFile(named: name, in: "") }
        try files.createDirectory(named: "zoo", in: "")
        #expect(files.entries(in: "").map(\.name) == ["zoo", "file9.txt", "file10.txt"])
        let nested = try files.createFile(named: " a.txt ", in: "zoo")
        #expect(nested == "zoo/a.txt")
        #expect(files.entries(in: "zoo").map(\.relativePath) == ["zoo/a.txt"])
    }

    /// Names that would leave the folder or damage the repository.
    @Test(arguments: ["", "  ", ".", "..", ".git", "../out.txt", "a/b"])
    func refusesUnsafeName(_ name: String) {
        #expect(throws: WorkingCopyFiles.FileOperationError.invalidName) { try files.createFile(named: name, in: "") }
        #expect(throws: WorkingCopyFiles.FileOperationError.invalidName) {
            try files.createDirectory(named: name, in: "")
        }
    }

    @Test func neverOverwritesAnExistingFile() throws {
        try files.createFile(named: "a.txt", in: "")
        try files.write(Data("mine".utf8), to: "a.txt")
        #expect(throws: WorkingCopyFiles.FileOperationError.alreadyExists("a.txt")) {
            try files.createFile(named: "a.txt", in: "")
        }
        let source = directory.appendingPathComponent("a.txt")
        try Data("imported".utf8).write(to: source)
        #expect(try files.importItem(from: source, into: "") == "a 2.txt")
        #expect(try files.importItem(from: source, into: "") == "a 3.txt")
        #expect(try String(contentsOf: files.url(for: "a.txt"), encoding: .utf8) == "mine")
        #expect(try String(contentsOf: files.url(for: "a 2.txt"), encoding: .utf8) == "imported")
    }

    @Test func importedGitFolderGetsAnotherName() throws {
        let source = directory.appendingPathComponent(".git")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        #expect(try files.importItem(from: source, into: "") != ".git")
    }
}
