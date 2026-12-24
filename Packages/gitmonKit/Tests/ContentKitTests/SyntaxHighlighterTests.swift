//
//  SyntaxHighlighterTests.swift
//  ContentKitTests
//

import Foundation
import Testing
@testable import ContentKit

@Suite("SyntaxHighlighter")
struct SyntaxHighlighterTests {

    /// The tokens written as `kind:text`, which is easy to compare.
    private func found(_ text: String, _ language: SyntaxLanguage) -> [String] {
        SyntaxHighlighter.tokens(in: text, language: language).map {
            "\($0.kind):\((text as NSString).substring(with: $0.range))"
        }
    }

    // MARK: - Languages

    @Test(arguments: [
        ("Sources/App.swift", SyntaxLanguage.swift), ("a.HPP", .cFamily), ("Dockerfile", .dockerfile),
        ("sub/Makefile", .makefile), (".env", .shell), ("Info.plist", .markup), ("x.yml", .yaml), ("a.tsx", .javaScript),
    ])
    func recognizesTheFileName(_ name: String, _ expected: SyntaxLanguage) {
        #expect(SyntaxLanguage(fileName: name, text: "") == expected)
    }

    @Test func recognizesScriptsByTheirFirstLine() {
        #expect(SyntaxLanguage(fileName: "run", text: "#!/usr/bin/env python3\n") == .python)
        #expect(SyntaxLanguage(fileName: "run", text: "#!/bin/bash\r\n# python") == .shell)
        #expect(SyntaxLanguage(fileName: "LICENSE", text: "Copyright") == nil)
        #expect(SyntaxLanguage(fileName: "notes.txt", text: "for you") == nil)
    }

    @Test(arguments: SyntaxLanguage.allCases)
    func everyLanguageHasRules(_ language: SyntaxLanguage) {
        let sample = "<a b=\"c\"> key: \"x\" 12 # y\n// z\n"
        #expect(!SyntaxHighlighter.tokens(in: sample, language: language).isEmpty)
    }

    // MARK: - Tokens

    @Test func swift() {
        let code = ##"@main struct App { let a = "x \(tr("k")) y" // 1"## + "\n/* a /* b */ c */ .default 0..<1.5e-3 }"
        let expected = [
            "attribute:@main", "keyword:struct", "type:App", "keyword:let", ##"string:"x \(tr("k")) y""##,
            "comment:// 1", "comment:/* a /* b */ c */", "number:0", "number:1.5e-3",
        ]
        #expect(found(code, .swift) == expected)
    }

    @Test func shell() {
        let code = "if [ $# -gt 1 ]; then cat <<EOF\ndon't\nEOF\necho \"$(a \"b\")\" --if $HOME # c"
        let expected = [
            "keyword:if", "number:1", "keyword:then", "string:\ndon't\nEOF", "keyword:echo", "string:\"$(a \"b\")\"",
            "property:$HOME", "comment:# c",
        ]
        #expect(found(code, .shell) == expected)
    }

    @Test func dataFormats() {
        #expect(found(#"{"a": ["b", true, 1]}"#, .json) == [#"property:"a""#, #"string:"b""#, "keyword:true", "number:1"])
        let yaml = ["property:name", "property:url", "comment:# c"]
        #expect(found("- name: don't\n  url: http://a/#b # c", .yaml) == yaml)
        #expect(found("[a.b]\nc = \"d\" # e", .settings) == ["attribute:[a.b]", "property:c", "string:\"d\"", "comment:# e"])
        #expect(found("a:hover { color: #fff }", .css) == ["property:color", "attribute:#fff"])
        #expect(found("select 'a' -- b", .sql) == ["keyword:select", "string:'a'", "comment:-- b"])
    }

    @Test func rustLifetimesAreNoStrings() {
        #expect(found("&'a x 'b' '\\n'", .rust) == ["string:'b'", "string:'\\n'"])
    }

    @Test func markupWithScript() {
        let code = "<!-- c --><a href=\"x\">t &amp; b</a><script>if (a<b) {}</script>"
        let expected = [
            "comment:<!-- c -->", "keyword:<a", "property:href", "string:\"x\"", "number:&amp;", "keyword:</a",
            "keyword:<script", "keyword:if", "keyword:</script",
        ]
        #expect(found(code, .markup) == expected)
    }

    /// Positions count in UTF-16, so characters before a token matter.
    @Test func positionsAreUTF16() {
        let tokens = SyntaxHighlighter.tokens(in: "😀é\r\n// x", language: .swift)
        #expect(tokens == [SyntaxToken(range: NSRange(location: 5, length: 4), kind: .comment)])
    }

    // MARK: - Damaged and extreme input

    /// A string that is not closed does not color the rest of the file.
    @Test func unclosedStringEndsAtTheLine() {
        #expect(found("\"abc\nlet", .swift) == ["string:\"abc", "keyword:let"])
        #expect(found("\"a\\", .swift) == ["string:\"a\\"])
    }

    @Test(arguments: SyntaxLanguage.allCases)
    func extremeInputStaysFastAndValid(_ language: SyntaxLanguage) {
        for piece in ["-", "\"", "'", "\"${", "\"\\(", "/*", "<<A ", "<a ", "{a:", "#[", " "] {
            let text = String(repeating: piece, count: 20_000)
            let start = ContinuousClock.now
            let tokens = SyntaxHighlighter.tokens(in: text, language: language)
            #expect(ContinuousClock.now - start < .seconds(5), "\(piece)")
            var end = 0
            for token in tokens {
                #expect(token.range.location >= end && token.range.length > 0)
                end = NSMaxRange(token.range)
            }
            #expect(end <= text.utf16.count)
        }
    }

    @Test func skipsVeryLongTexts() {
        let line = "let a = 1\n"
        let text = String(repeating: line, count: SyntaxHighlighter.maximumLength / line.count)
        #expect(!SyntaxHighlighter.tokens(in: text, language: .swift).isEmpty)
        #expect(SyntaxHighlighter.tokens(in: text + "x", language: .swift).isEmpty)
    }
}
