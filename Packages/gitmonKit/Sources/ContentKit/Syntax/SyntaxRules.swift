//
//  SyntaxRules.swift
//  ContentKit
//

/// How comments, strings, words and keys look in one language.
struct SyntaxRules: Sendable {

    typealias Units = [UInt16]

    /// A block comment, for example `/* … */`.
    struct BlockComment: Sendable {
        let open: Units, close: Units
        var nests = false

        init(_ open: String, _ close: String, nests: Bool = false) {
            self.open = Units(open.utf16)
            self.close = Units(close.utf16)
            self.nests = nests
        }
    }

    /// One way to write a string.
    struct StringRule: Sendable {
        let open: Units, close: Units
        /// Without this, a string ends at the end of the line. That keeps the
        /// damage small when a quote turns out not to start a string.
        let isMultiline: Bool
        /// A backslash takes away the meaning of the next character.
        let escapes: Bool
        /// Start of code inside the string, for example `\(` or `${`. That
        /// code can contain strings of its own.
        let interpolation: Units?
        /// Only a single character counts: `'a'` in Rust, where `'a` is a lifetime.
        let isCharacter: Bool

        init(
            _ open: String, _ close: String? = nil, multiline: Bool = false, escapes: Bool = true,
            interpolation: String? = nil, isCharacter: Bool = false
        ) {
            self.open = Units(open.utf16)
            self.close = Units((close ?? open).utf16)
            self.isMultiline = multiline
            self.escapes = escapes
            self.interpolation = interpolation.map { Units($0.utf16) }
            self.isCharacter = isCharacter
        }
    }

    /// Where a language has names of values that deserve their own color.
    enum KeyStyle: Sendable {
        /// A string followed by a colon.
        case json
        /// `key: value` at the start of a line.
        case yaml
        /// `key = value` and `[section]` at the start of a line.
        case settings
        /// `property: value` between braces.
        case css
    }

    var keywords: Set<String> = []
    /// Keywords are written in lowercase above, but may have capitals (SQL).
    var ignoresCase = false
    var lineComments: [Units] = []
    /// A comment only starts after a space, so `$#` and `http://` are none.
    var commentsNeedSpace = false
    var blockComments: [BlockComment] = []
    /// Tried in this order, so `"""` comes before `"`.
    var strings: [StringRule] = []
    /// A quote inside a word starts no string, as in the YAML text `don't`.
    var stringsNeedBoundary = false
    /// A name with a capital is a type.
    var hasTypes = false
    /// Characters that start an attribute or directive, such as `@` and `#`.
    var attributePrefixes: Units = []
    /// `$name` and `${name}` are variables.
    var hasVariables = false
    /// Words can contain a hyphen.
    var hyphenatedWords = false
    var hasHeredocs = false
    var keys: KeyStyle?
}

extension SyntaxRules {

    /// Splits a list of words separated by spaces or line ends.
    static func words(_ list: String) -> Set<String> {
        Set(list.split(whereSeparator: \.isWhitespace).map(String.init))
    }

    static func rules(for language: SyntaxLanguage) -> SyntaxRules { all[language] ?? SyntaxRules() }

    /// Built once, because the sets of keywords are large.
    private static let all: [SyntaxLanguage: SyntaxRules] = [
        .cFamily: .cFamily, .cSharp: .cSharp, .css: .css, .dart: .dart, .dockerfile: .dockerfile, .go: .go,
        .java: .java, .javaScript: .javaScript, .json: .json, .kotlin: .kotlin, .makefile: .makefile, .php: .php,
        .python: .python, .ruby: .ruby, .rust: .rust, .settings: .settings, .shell: .shell, .sql: .sql,
        .swift: .swift, .yaml: .yaml,
    ]
}
