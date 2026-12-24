//
//  SyntaxLanguage.swift
//  ContentKit
//

import Foundation

/// The languages ``SyntaxHighlighter`` knows. Closely related languages share
/// a case, because they look the same to a lexer.
public enum SyntaxLanguage: Sendable, CaseIterable {
    /// C, C++, Objective-C and Metal.
    case cFamily
    case cSharp, css, dart, dockerfile, go, java
    /// JavaScript and TypeScript.
    case javaScript
    case json, kotlin, makefile
    /// HTML, XML, SVG, property lists.
    case markup
    case php, python, ruby, rust
    /// INI, TOML and other `key = value` files.
    case settings
    case shell, sql, swift, yaml

    /// Recognizes the language by the name of the file or, for scripts without
    /// an extension, by the `#!` line. Nil when it is not a known language.
    public init?(fileName: String, text: String) {
        let name = (fileName as NSString).lastPathComponent.lowercased()
        let fileExtension = (name as NSString).pathExtension
        let language = Self.names[name] ?? Self.extensions[fileExtension] ?? Self.language(ofScript: text)
        guard let language else { return nil }
        self = language
    }

    private static let names: [String: SyntaxLanguage] = [
        "dockerfile": .dockerfile, "containerfile": .dockerfile,
        "makefile": .makefile, "gnumakefile": .makefile,
        "gemfile": .ruby, "rakefile": .ruby, "podfile": .ruby, "fastfile": .ruby,
        ".bashrc": .shell, ".bash_profile": .shell, ".profile": .shell, ".zshrc": .shell, ".zprofile": .shell,
        ".env": .shell, ".gitconfig": .settings, ".gitmodules": .settings, ".editorconfig": .settings,
        "package.resolved": .json, "podfile.lock": .yaml, "cargo.lock": .settings,
    ]

    private static let extensions: [String: SyntaxLanguage] = {
        let lists: [SyntaxLanguage: String] = [
            .cFamily: "c h cc cpp cxx hh hpp hxx m mm metal ino",
            .cSharp: "cs",
            .css: "css scss less",
            .dart: "dart",
            .dockerfile: "dockerfile",
            .go: "go",
            .java: "java",
            .javaScript: "js jsx mjs cjs ts tsx mts cts",
            .json: "json jsonc json5 geojson webmanifest xcstrings xcproj ipynb",
            .kotlin: "kt kts",
            .makefile: "mk mak",
            .markup: "html htm xhtml xml svg plist storyboard xib xsd xsl xslt entitlements xcprivacy vue svelte csproj",
            .php: "php phtml",
            .python: "py pyw pyi",
            .ruby: "rb rake gemspec podspec",
            .rust: "rs",
            .settings: "ini toml cfg conf properties xcconfig editorconfig service",
            .shell: "sh bash zsh ksh command env",
            .sql: "sql",
            .swift: "swift swiftinterface",
            .yaml: "yaml yml",
        ]
        var result: [String: SyntaxLanguage] = [:]
        for (language, list) in lists {
            for item in list.split(separator: " ") { result[String(item)] = language }
        }
        return result
    }()

    private static func language(ofScript text: String) -> SyntaxLanguage? {
        guard text.hasPrefix("#!") else { return nil }
        let line = text.prefix(200).prefix { !$0.isNewline }
        let interpreters: [(String, SyntaxLanguage)] = [
            ("python", .python), ("ruby", .ruby), ("node", .javaScript), ("deno", .javaScript), ("php", .php),
            ("swift", .swift), ("sh", .shell),
        ]
        return interpreters.first { line.contains($0.0) }?.1
    }
}
