//
//  SyntaxScanner+Strings.swift
//  ContentKit
//

extension SyntaxScanner {

    /// Code in strings in code in strings… is followed up to this depth, so
    /// that a crafted file cannot exhaust the stack.
    private static let maximumDepth = 16

    // MARK: - Strings

    mutating func scanString() -> Bool {
        guard let rule = stringRule() else { return false }
        let start = position
        skipString(rule, depth: 0)
        add(rules.keys == .json && isFollowedByColon() ? .property : .string, from: start)
        return true
    }

    /// The kind of string that starts at the current position.
    private func stringRule() -> SyntaxRules.StringRule? {
        guard mayStartString, let rule = rules.strings.first(where: { matches($0.open) }) else { return nil }
        if rules.stringsNeedBoundary, let previous = unit(position - 1), isWordUnit(previous) { return nil }
        if rule.isCharacter, unit(position + 1) != .backslash, unit(position + 2) != rule.close[0],
           unit(position + 3) != rule.close[0] || unit(position + 1).map(UTF16.isLeadSurrogate) != true { return nil }
        return rule
    }

    private mutating func skipString(_ rule: SyntaxRules.StringRule, depth: Int) {
        position += rule.open.count
        while position < text.count {
            if matches(rule.close) {
                position += rule.close.count
                return
            }
            if !rule.isMultiline, text[position].isNewline { return }
            if let interpolation = rule.interpolation, matches(interpolation) {
                position += interpolation.count
                skipCode(closedLike: interpolation, isMultiline: rule.isMultiline, depth: depth)
            } else if rule.escapes, text[position] == .backslash {
                position += 2
            } else {
                position += 1
            }
        }
        position = min(position, text.count)
    }

    /// Skips the code inside a string up to and including its closing bracket.
    private mutating func skipCode(closedLike interpolation: Units, isMultiline: Bool, depth: Int) {
        let open = interpolation[interpolation.count - 1]
        let close: UInt16 = open == .openBrace ? .closeBrace : .closeParenthesis
        var level = 1
        while position < text.count {
            let unit = text[position]
            if !isMultiline, unit.isNewline { return }
            if depth < Self.maximumDepth, let rule = stringRule() {
                skipString(rule, depth: depth + 1)
                continue
            }
            position += 1
            if unit == open { level += 1 }
            if unit == close { level -= 1 }
            if level == 0 { return }
        }
    }

    /// The text of a shell here-document: the lines after `<<WORD` up to a
    /// line with only that word.
    mutating func scanHeredoc() -> Bool {
        guard looksForHeredocs, text[position] == .less, unit(position + 1) == .less else { return false }
        guard unit(position + 2) != .less else { // <<< is something else
            position += 3
            return true
        }
        var start = position + 2
        while let unit = unit(start), unit == .hyphen || unit == .space || unit.isQuote { start += 1 }
        guard unit(start)?.isWordStart == true else { return false }
        let word = Units(text[start..<endOfWord(from: start)])

        skipLine()
        let body = position
        while position < text.count {
            position += 1 // the line end
            while unit(position) == .tab { position += 1 }
            let end = position + word.count
            if matches(word), unit(end)?.isNewline ?? true {
                position = end
                add(.string, from: body)
                return true
            }
            skipLine()
        }
        looksForHeredocs = false
        position = start
        return true
    }

    // MARK: - Keys

    /// Whether the next character that is not a space is a colon.
    private func isFollowedByColon() -> Bool {
        var index = position
        while let unit = unit(index), unit.isSpace { index += 1 }
        return unit(index) == .colon
    }

    mutating func scanKey() -> Bool {
        switch rules.keys {
        case .yaml, .settings: scanLineKey()
        case .css: scanCSSProperty()
        case .json, nil: false
        }
    }

    /// `key:` or `key =` at the start of a line, or a `[section]`.
    private mutating func scanLineKey() -> Bool {
        let start = position, isYAML = rules.keys == .yaml
        // Not at a hyphen: a long row of them would be walked back again and again.
        guard (text[start].isKeyUnit && text[start] != .hyphen) || text[start] == .openBracket,
              isAtLineStart() else { return false }
        if text[start] == .openBracket {
            guard !isYAML else { return false }
            while position < text.count, !text[position].isNewline, text[position] != .closeBracket { position += 1 }
            while unit(position) == .closeBracket { position += 1 } // [[table]] in TOML
            add(.attribute, from: start)
            return true
        }
        var end = start
        while let unit = unit(end), unit.isKeyUnit { end += 1 }
        var separator = end
        while let unit = unit(separator), unit == .space || unit == .tab { separator += 1 }
        if isYAML {
            guard unit(separator) == .colon, unit(separator + 1)?.isSpace ?? true else { return false }
        } else {
            guard unit(separator) == .equals else { return false }
        }
        position = end
        add(.property, from: start)
        return true
    }

    /// Only spaces, and hyphens of a YAML list, come before the position.
    private func isAtLineStart() -> Bool {
        var index = position - 1
        while let unit = unit(index), unit == .space || unit == .tab || unit == .hyphen { index -= 1 }
        return unit(index)?.isNewline ?? true
    }

    /// A name after `{` or `;` that is followed by a colon. Selectors such as
    /// `a:hover {` look the same, so what comes after decides.
    private mutating func scanCSSProperty() -> Bool {
        let start = position
        guard text[start].isWordStart || text[start] == .hyphen else { return false }
        var before = start - 1
        while let unit = unit(before), unit.isSpace { before -= 1 }
        guard let previous = unit(before), previous == .openBrace || previous == .semicolon else { return false }
        let end = endOfWord(from: start)
        guard unit(end) == .colon else { return false }
        for unit in text[end...].prefix(200) {
            if unit == .openBrace { return false }
            if unit == .semicolon || unit == .closeBrace { break }
        }
        position = end
        add(.property, from: start)
        return true
    }
}
