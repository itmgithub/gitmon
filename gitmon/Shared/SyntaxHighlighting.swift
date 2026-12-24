//
//  SyntaxHighlighting.swift
//  gitmon
//

import UIKit
import ContentKit

/// The setting for syntax highlighting, and its colors.
enum SyntaxHighlighting {

    /// `UserDefaults` key of the choice. Off by default.
    static let defaultsKey = "syntaxHighlighting"

    /// Finds the tokens off the main thread. Empty when the language of the
    /// file is not known.
    static func tokens(in text: String, fileName: String) async -> [SyntaxToken] {
        await Task.detached(priority: .userInitiated) {
            guard let language = SyntaxLanguage(fileName: fileName, text: text) else { return [] }
            return SyntaxHighlighter.tokens(in: text, language: language)
        }.value
    }

    /// Gives `storage` the colors of `tokens`, and the rest the normal color.
    static func apply(_ tokens: [SyntaxToken], to storage: NSTextStorage) {
        let text = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.addAttribute(.foregroundColor, value: UIColor.label, range: text)
        for token in tokens where NSMaxRange(token.range) <= text.length {
            storage.addAttribute(.foregroundColor, value: color(of: token.kind), range: token.range)
        }
        storage.endEditing()
    }

    /// The colors adapt to the light and dark theme. All have a contrast of at
    /// least 4.5:1 with the background (WCAG AA).
    static func color(of kind: SyntaxToken.Kind) -> UIColor {
        switch kind {
        case .comment: comment
        case .string: string
        case .number: number
        case .keyword: keyword
        case .type: type
        case .attribute: attribute
        case .property: property
        }
    }

    private static let comment = dynamic(light: 0x5D6C79, dark: 0x8A99A6)
    private static let string = dynamic(light: 0xB3261E, dark: 0xFF8170)
    private static let number = dynamic(light: 0x1C00CF, dark: 0xD9C97C)
    private static let keyword = dynamic(light: 0x9B2393, dark: 0xFF7AB2)
    private static let type = dynamic(light: 0x0B5F79, dark: 0x6BDFFF)
    private static let attribute = dynamic(light: 0x7A4A00, dark: 0xFFA14F)
    private static let property = dynamic(light: 0x2E6B3A, dark: 0x7FD98F)

    private static func dynamic(light: Int, dark: Int) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) }
    }

    private static func color(_ rgb: Int) -> UIColor {
        UIColor(
            red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: 1
        )
    }
}
