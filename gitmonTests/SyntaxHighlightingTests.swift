//
//  SyntaxHighlightingTests.swift
//  gitmonTests
//

import ContentKit
import Foundation
import Testing
import UIKit
@testable import gitmon

/// Turning the colors in the file viewer on and off.
@Suite("Syntax highlighting")
struct SyntaxHighlightingTests {

    private let app: TestApp
    private let session: RepositorySession

    init() throws {
        let repository = RepositoryConfiguration.https()
        app = TestApp([repository])
        try app.makeWorkingCopy(of: repository)
        session = app.dependencies.session(for: repository)
        try session.files.write(Data("let a = 1".utf8), to: "a.swift")
    }

    private func viewer(_ path: String = "a.swift") async -> FileViewerModel {
        let viewer = FileViewerModel(session: session, path: path, initialMode: .automatic)
        await viewer.load()
        return viewer
    }

    @Test func isOffUntilTurnedOn() async {
        let viewer = await viewer()
        #expect(viewer.content?.highlights == [])
        await viewer.updateHighlights(enabled: true)
        #expect(viewer.content?.highlights.map(\.kind) == [.keyword, .number])
        await viewer.updateHighlights(enabled: false)
        #expect(viewer.content?.highlights == [])
    }

    @Test func keepsColorsOnlyForTheSameText() async throws {
        let viewer = await viewer()
        await viewer.updateHighlights(enabled: true)
        await viewer.load()
        #expect(viewer.content?.highlights.count == 2)
        try session.files.write(Data("a".utf8), to: "a.swift")
        await viewer.load()
        #expect(viewer.content?.highlights == [])
    }

    @Test func unknownLanguagesStayPlain() async {
        let viewer = await viewer("README.md")
        await viewer.updateHighlights(enabled: true)
        #expect(viewer.content?.highlights == [])
    }

    @Test func colorsTheTextAndRemovesTheColors() {
        let storage = NSTextStorage(string: "let a")
        func color(at index: Int) -> UIColor? {
            storage.attribute(.foregroundColor, at: index, effectiveRange: nil) as? UIColor
        }
        let outside = SyntaxToken(range: NSRange(location: 4, length: 9), kind: .number)
        SyntaxHighlighting.apply([SyntaxToken(range: NSRange(location: 0, length: 3), kind: .keyword), outside], to: storage)
        #expect(color(at: 0) == SyntaxHighlighting.color(of: .keyword))
        #expect(color(at: 4) == .label)
        SyntaxHighlighting.apply([], to: storage)
        #expect(color(at: 0) == .label)
    }

    @Test(arguments: SyntaxToken.Kind.allCases, [UIUserInterfaceStyle.light, .dark])
    func colorsAreReadable(_ kind: SyntaxToken.Kind, _ style: UIUserInterfaceStyle) {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let text = luminance(SyntaxHighlighting.color(of: kind).resolvedColor(with: traits))
        let background = luminance(UIColor.systemBackground.resolvedColor(with: traits))
        #expect((max(text, background) + 0.05) / (min(text, background) + 0.05) >= 4.5)
    }

    /// Relative luminance as WCAG defines it.
    private func luminance(_ color: UIColor) -> Double {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let linear = [red, green, blue].map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
