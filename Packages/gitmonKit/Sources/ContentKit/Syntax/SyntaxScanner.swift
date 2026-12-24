//
//  SyntaxScanner.swift
//  ContentKit
//

import Foundation

/// Reads source code from start to end and collects its tokens.
///
/// Works on UTF-16 code units, because UIKit counts in those and because
/// comparing numbers is much faster than comparing `Character`s. `position`
/// only moves forward; looking ahead is limited, so no input makes it slow.
struct SyntaxScanner {

    typealias Units = [UInt16]

    let text: Units
    let rules: SyntaxRules
    var position = 0
    /// False once a here-document without an end was found. Looking for the
    /// end of each next one could take very long in a damaged file.
    var looksForHeredocs: Bool
    private(set) var tokens: [SyntaxToken] = []
    /// Per ASCII character: a comment or a string can start with it. Trying
    /// every pattern at every position would be slow.
    private let startsComment: [Bool], startsString: [Bool]

    init(text: Units, rules: SyntaxRules) {
        self.text = text
        self.rules = rules
        looksForHeredocs = rules.hasHeredocs
        startsComment = Self.table(of: rules.lineComments + rules.blockComments.map(\.open))
        startsString = Self.table(of: rules.strings.map(\.open))
    }

    private static func table(of patterns: [Units]) -> [Bool] {
        var table = [Bool](repeating: false, count: 128)
        for pattern in patterns { table[Int(pattern[0])] = true }
        return table
    }

    mutating func scan() -> [SyntaxToken] {
        while position < text.count {
            let found = scanComment() || scanKey() || scanHeredoc() || scanString() || scanAttribute()
                || scanVariable() || scanNumber() || scanWord()
            if !found { position += 1 }
        }
        return tokens
    }

    // MARK: - Helpers

    /// Whether a string might start at the current position.
    var mayStartString: Bool { text[position] < 128 && startsString[Int(text[position])] }

    /// The code unit at `index`, or nil outside the text.
    func unit(_ index: Int) -> UInt16? { text.indices.contains(index) ? text[index] : nil }

    /// The text at `index` (default: the current position) starts with `pattern`.
    func matches(_ pattern: Units, at index: Int? = nil) -> Bool {
        let start = index ?? position
        guard start + pattern.count <= text.count else { return false }
        for offset in pattern.indices where text[start + offset] != pattern[offset] { return false }
        return true
    }

    /// Adds a token from `start` to the current position.
    mutating func add(_ kind: SyntaxToken.Kind, from start: Int) {
        position = min(position, text.count) // an escape at the very end
        guard position > start else { return }
        tokens.append(SyntaxToken(range: NSRange(location: start, length: position - start), kind: kind))
    }

    func isWordUnit(_ unit: UInt16) -> Bool {
        unit.isWordStart || unit.isDigit || (rules.hyphenatedWords && unit == .hyphen)
    }

    /// The first position from `index` where no word continues.
    func endOfWord(from index: Int) -> Int {
        var end = index
        while end < text.count, isWordUnit(text[end]) { end += 1 }
        return end
    }

    mutating func skipLine() {
        while position < text.count, !text[position].isNewline { position += 1 }
    }

    // MARK: - Comments

    private mutating func scanComment() -> Bool {
        guard text[position] < 128, startsComment[Int(text[position])] else { return false }
        let start = position
        if let comment = rules.blockComments.first(where: { matches($0.open) }) {
            skipBlockComment(comment)
            add(.comment, from: start)
            return true
        }
        guard rules.lineComments.contains(where: { matches($0) }) else { return false }
        if rules.commentsNeedSpace, let previous = unit(position - 1), !previous.isSpace, previous != .semicolon {
            return false
        }
        skipLine()
        add(.comment, from: start)
        return true
    }

    private mutating func skipBlockComment(_ comment: SyntaxRules.BlockComment) {
        var depth = 1
        position += comment.open.count
        while position < text.count {
            if matches(comment.close) {
                position += comment.close.count
                depth -= 1
                if depth == 0 { return }
            } else if comment.nests, matches(comment.open) {
                position += comment.open.count
                depth += 1
            } else {
                position += 1
            }
        }
    }

    // MARK: - Words

    /// `@name`, `#name` or, in Rust, `#[…]`.
    private mutating func scanAttribute() -> Bool {
        guard rules.attributePrefixes.contains(text[position]), let next = unit(position + 1) else { return false }
        let start = position
        if text[position] == .hash, next == .openBracket || next == .exclamation {
            while position < text.count, !text[position].isNewline, text[position] != .closeBracket { position += 1 }
            if unit(position) == .closeBracket { position += 1 }
        } else {
            let end = endOfWord(from: position + 1)
            guard end > position + 1 else { return false }
            position = end
        }
        add(.attribute, from: start)
        return true
    }

    /// `$name`, `${…}` or `$1`.
    private mutating func scanVariable() -> Bool {
        guard rules.hasVariables, text[position] == .dollar, let next = unit(position + 1) else { return false }
        let start = position
        if next == .openBrace {
            while position < text.count, !text[position].isNewline, text[position] != .closeBrace { position += 1 }
            if unit(position) == .closeBrace { position += 1 }
        } else {
            guard next.isWordStart || next.isDigit else { return false }
            position = endOfWord(from: position + 1)
        }
        add(.property, from: start)
        return true
    }

    private mutating func scanNumber() -> Bool {
        guard text[position].isDigit else { return false }
        let start = position
        let isHexadecimal = text[position] == .zero && (unit(position + 1).map { $0 | 0x20 } == .x)
        while let unit = unit(position) {
            let next = self.unit(position + 1)
            if unit.isDigit || unit.isWordStart {
                position += 1
                // The sign of an exponent: 1e-5.
                if !isHexadecimal, unit | 0x20 == .e, next == .hyphen || next == .plus,
                   self.unit(position + 1)?.isDigit == true { position += 1 }
            } else if unit == .dot, next?.isDigit == true {
                position += 1
            } else {
                break
            }
        }
        add(.number, from: start)
        return true
    }

    private mutating func scanWord() -> Bool {
        guard text[position].isWordStart else { return false }
        let start = position
        position = endOfWord(from: start)
        // `.default` and `--if` are names, not keywords.
        let previous = unit(start - 1)
        let isMember = previous == .dot && unit(start - 2) != .dot
        let isPartOfName = rules.hyphenatedWords && (previous == .hyphen || previous == .slash)
        if !isMember, !isPartOfName, isKeyword(text[start..<position]) {
            add(.keyword, from: start)
        } else if rules.hasTypes, text[start].isUppercase, text[start..<position].contains(where: \.isLowercase) {
            add(.type, from: start)
        }
        return true
    }

    private func isKeyword(_ word: ArraySlice<UInt16>) -> Bool {
        guard word.count <= 20 else { return false } // longer than every keyword
        let string = String(decoding: word, as: UTF16.self)
        return rules.keywords.contains(rules.ignoresCase ? string.lowercased() : string)
    }
}
