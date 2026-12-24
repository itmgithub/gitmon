//
//  RepositoryStore.swift
//  gitmon
//

import Foundation
import Observation

/// Loads and saves the list of repository configurations.
protocol RepositoryPersisting {
    func load() throws -> [RepositoryConfiguration]
    func save(_ repositories: [RepositoryConfiguration]) throws
    /// Moves a list that cannot be read out of the way, without deleting it.
    func setAside() throws
}

/// Stores the configurations as JSON file in Application Support.
struct JSONFileRepositoryPersistence: RepositoryPersisting {
    let fileURL: URL

    func load() throws -> [RepositoryConfiguration] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([RepositoryConfiguration].self, from: Data(contentsOf: fileURL))
    }

    func save(_ repositories: [RepositoryConfiguration]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(repositories).write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    func setAside() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let name = "repositories-unreadable-\(Int(Date.now.timeIntervalSince1970)).json"
        try FileManager.default.moveItem(at: fileURL, to: fileURL.deletingLastPathComponent().appendingPathComponent(name))
    }
}

/// Keeps nothing on disk; for previews and tests.
final class InMemoryRepositoryPersistence: RepositoryPersisting {
    private var repositories: [RepositoryConfiguration]
    init(_ repositories: [RepositoryConfiguration] = []) { self.repositories = repositories }
    func load() throws -> [RepositoryConfiguration] { repositories }
    func save(_ repositories: [RepositoryConfiguration]) throws { self.repositories = repositories }
    func setAside() throws { repositories = [] }
}

/// Why the store refuses to save.
enum RepositoryStoreError: Error {
    /// The list was not read, so saving would overwrite it.
    case notLoaded
}

/// The observable source of truth for configured repositories.
@Observable
final class RepositoryStore {

    /// All repositories, in the order they were added.
    private(set) var repositories: [RepositoryConfiguration] = []

    /// Why the list could not be read, if so. Nothing is saved until
    /// ``load()`` succeeds, so an unreadable list is never overwritten.
    private(set) var loadError: Error?

    @ObservationIgnored private let persistence: RepositoryPersisting

    init(persistence: RepositoryPersisting) {
        self.persistence = persistence
        load()
    }

    /// Reads the list; also used to try again after a failure, for example
    /// because the device was still locked.
    func load() {
        do {
            repositories = try persistence.load()
            loadError = nil
        } catch {
            loadError = error
        }
    }

    /// Starts with an empty list after a failed load. The unreadable file is
    /// kept under another name.
    func startOver() throws {
        guard loadError != nil else { return }
        try persistence.setAside()
        load()
    }

    func repository(with id: UUID) -> RepositoryConfiguration? {
        repositories.first { $0.id == id }
    }

    /// Adds a new or replaces an existing configuration (matched by id).
    func upsert(_ configuration: RepositoryConfiguration) throws {
        guard loadError == nil else { throw RepositoryStoreError.notLoaded }
        if let index = repositories.firstIndex(where: { $0.id == configuration.id }) {
            repositories[index] = configuration
        } else {
            repositories.append(configuration)
        }
        try persistence.save(repositories)
    }

    func remove(id: UUID) throws {
        guard loadError == nil else { throw RepositoryStoreError.notLoaded }
        repositories.removeAll { $0.id == id }
        try persistence.save(repositories)
    }
}
