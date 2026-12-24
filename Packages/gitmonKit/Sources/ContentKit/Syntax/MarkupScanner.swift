//
//  MarkupScanner.swift
//  ContentKit
//

import Foundation

/// Finds the tags, attributes and comments in HTML and XML. The contents of
/// `<script>` and `<style>` are read as JavaScript and CSS.
struct MarkupScanner {

    typealias Units = [UInt16]

    private static let commentOpen = Units("<!--".utf16), commentClose = Units("-->".utf16)
    private static let dataOpen = Units("<![CDATA[".utf16), dataClose = Units("]]>".utf16)
    private static let embedded: [(name: String, close: Units, language: SyntaxLanguage)] = [
        ("script", Units("</script".utf16), .javaScript), ("style", Units("</style".utf16), .css),
    ]

    /// Its helpers are used, not its rules.
    private var scanner: SyntaxScanner
    /// Tokens of this file and of embedded code, in order.
    private var tokens: [SyntaxToken] = []

    init(text: Units) {
        scanner = SyntaxScanner(text: text, rules: SyntaxRules(hyphenatedWords: true))
    }

    mutating func scan() -> [SyntaxToken] {
        while scanner.position < scanner.text.count {
            let start = scanner.position
            switch scanner.text[start] {
            case .less where scanner.matches(Self.commentOpen):
                skip(past: Self.commentClose)
                add(.comment, from: start)
            case .less where scanner.matches(Self.dataOpen):
                skip(past: Self.dataClose)
                add(.string, from: start)
            case .less:
                scanTag()
            case .ampersand:
                scanEntity()
            default:
                scanner.position += 1
            }
        }
        return tokens
    }

    // MARK: - Private

    private mutating func add(_ kind: SyntaxToken.Kind, from start: Int) {
        guard scanner.position > start else { return }
        tokens.append(SyntaxToken(range: NSRange(location: start, length: scanner.position - start), kind: kind))
    }

    /// Moves to just after `pattern`, or to the end of the text.
    private mutating func skip(past pattern: Units) {
        while scanner.position < scanner.text.count, !scanner.matches(pattern) { scanner.position += 1 }
        scanner.position = min(scanner.position + pattern.count, scanner.text.count)
    }

    /// The end of a name such as `xsl:template` or `data-id`.
    private func endOfName(from index: Int) -> Int {
        var end = index
        while let unit = scanner.unit(end), scanner.isWordUnit(unit) || unit == .colon || unit == .dot { end += 1 }
        return end
    }

    /// `&amp;` or `&#160;`
    private mutating func scanEntity() {
        let start = scanner.position
        var end = start + 1
        if scanner.unit(end) == .hash { end += 1 }
        end = scanner.endOfWord(from: end)
        guard end > start + 1, scanner.unit(end) == .semicolon else {
            scanner.position += 1
            return
        }
        scanner.position = end + 1
        add(.number, from: start)
    }

    private mutating func scanTag() {
        let start = scanner.position
        scanner.position += 1
        let mark = scanner.unit(scanner.position)
        let isDeclaration = mark == .question || mark == .exclamation // <?xml … ?> and <!DOCTYPE …>
        if isDeclaration || mark == .slash { scanner.position += 1 }
        guard scanner.unit(scanner.position)?.isWordStart == true else { return }
        let nameStart = scanner.position
        scanner.position = endOfName(from: nameStart)
        let name = String(decoding: scanner.text[nameStart..<scanner.position], as: UTF16.self).lowercased()
        add(isDeclaration ? .attribute : .keyword, from: start)

        let isSelfClosing = scanAttributes()
        if mark != .slash, !isSelfClosing, let code = Self.embedded.first(where: { $0.name == name }) {
            scanEmbedded(code.language, until: code.close)
        }
    }

    /// Reads up to and including the `>` of a tag.
    /// - Returns: whether the tag ends with `/>`.
    private mutating func scanAttributes() -> Bool {
        while let unit = scanner.unit(scanner.position) {
            let start = scanner.position
            if unit == .greater {
                scanner.position += 1
                return scanner.unit(start - 1) == .slash
            }
            if unit == .less { return true } // the tag was never closed
            if unit.isQuote {
                skipQuoted(unit)
                add(.string, from: start)
            } else if unit.isWordStart {
                scanner.position = endOfName(from: start)
                add(.property, from: start)
            } else {
                scanner.position += 1
            }
        }
        return true
    }

    private mutating func skipQuoted(_ quote: UInt16) {
        scanner.position += 1
        while let unit = scanner.unit(scanner.position), unit != quote { scanner.position += 1 }
        scanner.position = min(scanner.position + 1, scanner.text.count)
    }

    private mutating func scanEmbedded(_ language: SyntaxLanguage, until close: Units) {
        let start = scanner.position
        while scanner.position < scanner.text.count, !scanner.matches(close) { scanner.position += 1 }
        var code = SyntaxScanner(text: Units(scanner.text[start..<scanner.position]), rules: .rules(for: language))
        tokens += code.scan().map {
            SyntaxToken(range: NSRange(location: $0.range.location + start, length: $0.range.length), kind: $0.kind)
        }
    }
}
