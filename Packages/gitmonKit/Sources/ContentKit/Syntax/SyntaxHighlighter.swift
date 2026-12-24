//
//  SyntaxHighlighter.swift
//  ContentKit
//

import Foundation

/// A part of a source text that gets its own color.
public struct SyntaxToken: Sendable, Equatable {

    public enum Kind: Sendable, CaseIterable {
        case comment, string, number, keyword
        /// A name that starts with a capital, in languages where that means a type.
        case type
        /// `@attribute`, `#directive`, `[section]` and the like.
        case attribute
        /// A key, variable, or attribute of a tag.
        case property
    }

    /// Position in UTF-16 code units, as `NSRange` and UIKit use it.
    public let range: NSRange
    public let kind: Kind

    public init(range: NSRange, kind: Kind) {
        self.range = range
        self.kind = kind
    }
}

/// Finds the comments, strings, keywords and so on in source code.
///
/// This is a lexer, not a parser: it knows how words and strings look in a
/// language, not what they mean. It reads the text once from start to end, so
/// the time it takes grows linearly with the length, also for damaged files.
public enum SyntaxHighlighter {

    /// Longer texts (in UTF-16 code units) are not highlighted, because
    /// coloring them would make opening the file slow.
    public static let maximumLength = 1_000_000

    /// The tokens in order of position, without overlap. Text in between has
    /// no special meaning. Empty for texts above ``maximumLength``.
    public static func tokens(in text: String, language: SyntaxLanguage) -> [SyntaxToken] {
        let units = Array(text.utf16)
        guard units.count <= maximumLength else { return [] }
        if language == .markup {
            var scanner = MarkupScanner(text: units)
            return scanner.scan()
        }
        var scanner = SyntaxScanner(text: units, rules: .rules(for: language))
        return scanner.scan()
    }
}
