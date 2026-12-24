//
//  LocalizationTests.swift
//  gitmonTests
//

import Foundation
import Testing
import GitKit
@testable import gitmon

/// Languages, and a text for every error.
@Suite("Localization")
struct LocalizationTests {

    /// The texts of one language, as shipped in the app.
    private func texts(_ language: String) throws -> [String: String] {
        let url = try #require(Bundle.main.url(
            forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language
        ))
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    @Test func bothLanguagesHaveTheSameTexts() throws {
        let english = try texts("en"), dutch = try texts("nl")
        #expect(english.count > 100)
        #expect(Set(english.keys) == Set(dutch.keys))
    }

    /// A different number of placeholders would show wrong text or crash.
    @Test func placeholdersMatch() throws {
        let english = try texts("en"), dutch = try texts("nl")
        func placeholders(_ text: String?) -> [String] {
            (text ?? "").matches(of: /%(\d+\$)?(@|l*[du])/).map { String($0.output.2) }.sorted()
        }
        for (key, text) in english { #expect(placeholders(text) == placeholders(dutch[key]), "\(key)") }
    }

    @Test(arguments: [
        (["nl-NL", "en"], "nl"), (["fr-FR", "nl"], "nl"), (["en-GB"], "en"), (["fr", "de"], "en"), ([], "en"),
    ])
    func followsTheSystemLanguage(_ preferred: [String], _ expected: String) {
        #expect(LocalizationManager.resolve(preferred) == expected)
    }

    @Test func remembersTheChosenLanguage() throws {
        let suite = "gitmonTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = LocalizationManager(defaults: defaults) { ["en"] }
        #expect(manager.languageCode == "en")
        manager.language = .dutch
        #expect(manager.string("common.cancel") == "Annuleren")
        #expect(LocalizationManager(defaults: defaults) { ["en"] }.languageCode == "nl")
    }

    /// A missing translation shows up as its key.
    @Test(arguments: [
        GitError.notARepository, .authenticationRequired, .authenticationFailed, .unsupportedAuthentication,
        .invalidPrivateKey(detail: "d"), .hostKeyRejected(host: "h", fingerprint: "SHA256:f"),
        .insecureConnection(host: "h"), .redirectedToOtherServer(host: "h"), .nothingToCommit, .detachedHead,
        .invalidBranchName("b"), .branchExists("b"), .mergeInProgress,
        .noRemote, .mergeConflicts(paths: ["a"]), .localChangesWouldBeOverwritten,
        .pushRejected(reference: "r", reason: "x"),
        .network(.hostNotFound, detail: ""), .network(.connectionRefused, detail: ""), .network(.timedOut, detail: ""),
        .network(.offline, detail: ""), .network(.untrustedCertificate, detail: ""),
        .network(.httpStatus(404), detail: ""), .network(.httpStatus(503), detail: ""),
        .network(.httpStatus(418), detail: ""), .network(.repositoryNotFound, detail: ""), .network(.other, detail: ""),
    ])
    func everyGitErrorHasAText(_ error: GitError) {
        let presentation = ErrorPresentation(error)
        #expect(!presentation.title.hasPrefix("error."))
        #expect(!presentation.message.hasPrefix("error."))
    }
}
