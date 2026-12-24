//
//  RepositoryStoreTests.swift
//  gitmonTests
//

import Foundation
import Testing
@testable import gitmon

/// Loading and saving the list of repositories, on a real file.
@Suite("Repository list")
final class RepositoryStoreTests {

    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("gitmonTests-\(UUID().uuidString)")
    private var file: URL { directory.appendingPathComponent("repositories.json") }

    deinit { try? FileManager.default.removeItem(at: directory) }

    private func makeStore() -> RepositoryStore {
        RepositoryStore(persistence: JSONFileRepositoryPersistence(fileURL: file))
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    @Test func startsEmptyWithoutFile() {
        let store = makeStore()
        #expect(store.repositories.isEmpty)
        #expect(store.loadError == nil)
    }

    @Test func savedListIsReadBack() throws {
        var repository = RepositoryConfiguration.ssh(savesPassphrase: false)
        repository.trustedHostKey = .init(host: "example.com", fingerprint: "SHA256:abc")
        repository.createdAt = Date(timeIntervalSince1970: 1_700_000_000)
        try makeStore().upsert(repository)
        #expect(makeStore().repositories == [repository])
    }

    @Test func changesAndRemovesById() throws {
        let store = makeStore()
        var first = RepositoryConfiguration.https()
        let second = RepositoryConfiguration.https()
        try store.upsert(first)
        try store.upsert(second)
        first.name = "renamed"
        try store.upsert(first)
        #expect(store.repositories.map(\.name) == ["renamed", "repo"])
        try store.remove(id: first.id)
        #expect(makeStore().repositories.map(\.id) == [second.id])
    }

    // MARK: - Unreadable list

    @Test func unreadableListIsNeverOverwritten() throws {
        try write("[{broken")
        let store = makeStore()
        #expect(store.loadError != nil)
        #expect(throws: RepositoryStoreError.notLoaded) { try store.upsert(.https()) }
        #expect(throws: RepositoryStoreError.notLoaded) { try store.remove(id: UUID()) }
        #expect(try String(contentsOf: file, encoding: .utf8) == "[{broken")
    }

    @Test func startingOverKeepsTheUnreadableFile() throws {
        try write("[{broken")
        let store = makeStore()
        try store.startOver()
        #expect(store.loadError == nil)
        try store.upsert(.https())
        let kept = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("repositories-unreadable-") }
        #expect(kept.count == 1)
        #expect(try String(contentsOf: #require(kept.first), encoding: .utf8) == "[{broken")
    }

    @Test func startingOverDoesNothingToAReadableList() throws {
        let store = makeStore()
        try store.upsert(.https())
        try store.startOver()
        #expect(store.repositories.count == 1)
        #expect(makeStore().repositories.count == 1)
    }

    @Test func canTryAgain() throws {
        try write("[{broken")
        let store = makeStore()
        try write("[]")
        store.load()
        #expect(store.loadError == nil)
    }

    // MARK: - Older versions

    /// The first version did not write the later fields.
    @Test func readsListOfTheFirstVersion() throws {
        try write("""
        [{"id": "6F1C9A52-7A0B-4C8E-9C57-0F3E3B1D2A10", "name": "old",
          "remoteURL": "ssh://git@example.com/old.git", "authentication": "sshKey"}]
        """)
        let store = makeStore()
        let repository = try #require(store.repositories.first)
        #expect(store.loadError == nil)
        #expect(repository.name == "old")
        #expect(repository.username == "")
        #expect(repository.trustedHostKey == nil)
        // It always stored the passphrase.
        #expect(repository.savesPassphrase)
    }
}
