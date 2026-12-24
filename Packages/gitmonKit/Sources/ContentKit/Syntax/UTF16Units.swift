//
//  UTF16Units.swift
//  ContentKit
//

/// Names for the UTF-16 code units the syntax scanners look at.
extension UInt16 {

    static let tab: UInt16 = 0x09
    static let space: UInt16 = 0x20
    static let exclamation: UInt16 = 0x21
    static let hash: UInt16 = 0x23
    static let dollar: UInt16 = 0x24
    static let ampersand: UInt16 = 0x26
    static let closeParenthesis: UInt16 = 0x29
    static let plus: UInt16 = 0x2B
    static let hyphen: UInt16 = 0x2D
    static let dot: UInt16 = 0x2E
    static let slash: UInt16 = 0x2F
    static let zero: UInt16 = 0x30
    static let colon: UInt16 = 0x3A
    static let semicolon: UInt16 = 0x3B
    static let less: UInt16 = 0x3C
    static let equals: UInt16 = 0x3D
    static let greater: UInt16 = 0x3E
    static let question: UInt16 = 0x3F
    static let openBracket: UInt16 = 0x5B
    static let backslash: UInt16 = 0x5C
    static let closeBracket: UInt16 = 0x5D
    static let e: UInt16 = 0x65
    static let x: UInt16 = 0x78
    static let openBrace: UInt16 = 0x7B
    static let closeBrace: UInt16 = 0x7D

    var isNewline: Bool { self == 0x0A || self == 0x0D }
    var isSpace: Bool { self == .space || self == .tab || isNewline }
    var isDigit: Bool { (0x30...0x39).contains(self) }
    var isUppercase: Bool { (0x41...0x5A).contains(self) }
    var isLowercase: Bool { (0x61...0x7A).contains(self) }
    var isQuote: Bool { self == 0x22 || self == 0x27 }
    /// A letter, an underscore, or anything outside ASCII.
    var isWordStart: Bool { isLowercase || isUppercase || self == 0x5F || self >= 0x80 }
    /// Can be part of a key in YAML, TOML or INI.
    var isKeyUnit: Bool { isWordStart || isDigit || self == .hyphen || self == .dot || self == .slash || self == .dollar }
}
