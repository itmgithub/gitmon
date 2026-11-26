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
}

/// Keeps nothing on disk; for previews and tests.
final class InMemoryRepositoryPersistence: RepositoryPersisting {
    private var repositories: [RepositoryConfiguration]
    init(_ repositories: [RepositoryConfiguration] = []) { self.repositories = repositories }
    func load() throws -> [RepositoryConfiguration] { repositories }
    func save(_ repositories: [RepositoryConfiguration]) throws { self.repositories = repositories }
}

/// The observable source of truth for configured repositories.
@Observable
final class RepositoryStore {

    /// All repositories, in the order they were added.
    private(set) var repositories: [RepositoryConfiguration] = []

    /// Error of the last load or save, if any.
    private(set) var lastError: Error?

    @ObservationIgnored private let persistence: RepositoryPersisting

    init(persistence: RepositoryPersisting) {
        self.persistence = persistence
        do {
            repositories = try persistence.load()
        } catch {
            lastError = error
        }
    }

    func repository(with id: UUID) -> RepositoryConfiguration? {
        repositories.first { $0.id == id }
    }

    /// Adds a new or replaces an existing configuration (matched by id).
    func upsert(_ configuration: RepositoryConfiguration) throws {
        if let index = repositories.firstIndex(where: { $0.id == configuration.id }) {
            repositories[index] = configuration
        } else {
            repositories.append(configuration)
        }
        try persist()
    }

    func remove(id: UUID) throws {
        repositories.removeAll { $0.id == id }
        try persist()
    }

    private func persist() throws {
        do {
            try persistence.save(repositories)
            lastError = nil
        } catch {
            lastError = error
            throw error
        }
    }
}
