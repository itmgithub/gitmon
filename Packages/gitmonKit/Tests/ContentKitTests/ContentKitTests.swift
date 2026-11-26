//
//  ContentKitTests.swift
//  ContentKitTests
//

import Foundation
import Testing
@testable import ContentKit

@Suite("FileContentClassifier")
struct FileContentClassifierTests {

    @Test func utf8TextIsText() {
        #expect(FileContentClassifier.classify(Data("Hallo wereld – ✓\n".utf8), fileName: "a.txt") == .text(encoding: .utf8))
    }

    @Test func markdownExtensionIsMarkdown() {
        #expect(FileContentClassifier.classify(Data("# Title".utf8), fileName: "README.MD") == .markdown(encoding: .utf8))
    }

    @Test func nulByteMeansBinary() {
        #expect(FileContentClassifier.classify(Data([0x7F, 0x45, 0x4C, 0x46, 0x00, 0x01]), fileName: "program") == .binary)
    }

    @Test func imagesAreMedia() {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00])
        // Recognised by content, not by name.
        #expect(FileContentClassifier.classify(png, fileName: "misnamed.txt") == .media(.png))
        #expect(FileContentClassifier.classify(Data("not an image".utf8), fileName: "logo.png") == .text(encoding: .utf8))
    }

    @Test func binaryMarkdownIsBinary() {
        #expect(FileContentClassifier.classify(Data([0x00, 0xFF]), fileName: "weird.md") == .binary)
    }

    @Test func latin1TextIsReadable() {
        let data = "Caf\u{E9} cr\u{E8}me".data(using: .isoLatin1)!
        #expect(FileContentClassifier.classify(data, fileName: "menu.txt") == .text(encoding: .windowsCP1252))
    }

    @Test func randomHighBytesAreBinary() {
        let data = Data((0..<200).map { UInt8(0x80 + $0 % 32) })
        #expect(FileContentClassifier.classify(data, fileName: "blob") == .binary)
    }

    @Test func emptyFileIsText() {
        #expect(FileContentClassifier.classify(Data(), fileName: "empty") == .text(encoding: .utf8))
    }
}

@Suite("HexFormatter")
struct HexFormatterTests {

    @Test func formatsRow() {
        let data = Data("Hello, hex view!".utf8 + [0x00, 0x7F])
        #expect(HexFormatter.rowCount(forByteCount: data.count, bytesPerRow: 16) == 2)
        let first = HexFormatter.row(0, of: data, bytesPerRow: 16)
        #expect(first.offsetText == "00000000")
        #expect(first.asciiText == "Hello, hex view!")
        let second = HexFormatter.row(1, of: data, bytesPerRow: 16)
        #expect(second.offsetText == "00000010")
        #expect(second.asciiText == "..")
        #expect(second.hexText.hasPrefix("00 7F"))
        #expect(HexFormatter.rowCount(forByteCount: data.count) == 3)
    }

    @Test func editableTextRoundTrips() throws {
        let data = Data((0...255).map { UInt8($0) })
        let text = HexFormatter.editableText(for: data)
        #expect(text.split(separator: "\n").count == 256 / HexFormatter.defaultBytesPerRow)
        #expect(try HexFormatter.parse(text) == data)
    }

    @Test func largeDataRoundTripsQuickly() throws {
        let data = Data((0..<(2 * 1024 * 1024)).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let start = Date()
        let text = HexFormatter.editableText(for: data)
        #expect(try HexFormatter.parse(text) == data)
        #expect(Date().timeIntervalSince(start) < 10)
    }

    @Test func parseIgnoresWhitespaceAndCase() throws {
        #expect(try HexFormatter.parse("48 65\n6c6C 6f") == Data("Hello".utf8))
    }

    @Test func parseRejectsInvalidInput() {
        #expect(throws: HexFormatter.ParseError.invalidCharacter("Z", position: 4)) {
            try HexFormatter.parse("00 Z1")
        }
        #expect(throws: HexFormatter.ParseError.oddNumberOfDigits) {
            try HexFormatter.parse("ABC")
        }
    }
}

@Suite("MarkdownDocument")
struct MarkdownDocumentTests {

    @Test func splitsIntoBlocks() {
        let markdown = """
        # Title

        Some *emphasis* here.

        - one
        - two

        1. first

        ```swift
        let x = 1
        ```

        > quoted

        ---
        """
        let kinds = MarkdownDocument(parsing: markdown).blocks.map(\.kind)
        #expect(kinds == [
            .heading(level: 1),
            .paragraph,
            .listItem(marker: .bullet, depth: 1),
            .listItem(marker: .bullet, depth: 1),
            .listItem(marker: .number(1), depth: 1),
            .codeBlock(language: "swift"),
            .paragraph,
            .thematicBreak,
        ])
        let document = MarkdownDocument(parsing: markdown)
        #expect(String(document.blocks[5].content.characters) == "let x = 1")
        #expect(document.blocks[6].quoteDepth == 1)
    }

    @Test func parsesTables() throws {
        let document = MarkdownDocument(parsing: """
        | A | B |
        |---|---|
        | 1 | 2 |
        | 3 | 4 |
        """)
        let block = try #require(document.blocks.first)
        guard case let .table(rows, headerRowCount) = block.kind else {
            Issue.record("Expected a table, got \(block.kind)")
            return
        }
        #expect(headerRowCount == 1)
        #expect(rows.map { $0.map { String($0.characters) } } == [["A", "B"], ["1", "2"], ["3", "4"]])
    }
}

@Suite("MediaFormat")
struct MediaFormatTests {

    private static func bytes(_ values: [UInt8], _ ascii: String = "", padTo length: Int = 32) -> Data {
        var data = Data(values) + Data(ascii.utf8)
        data += Data(repeating: 0, count: max(0, length - data.count))
        return data
    }

    @Test(arguments: [
        (bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), MediaFormat.png),
        (bytes([0xFF, 0xD8, 0xFF, 0xE0]), .jpeg),
        (bytes([], "GIF89a"), .gif),
        (bytes([], "GIF87a"), .gif),
        (bytes([], "RIFF\u{0}\u{0}\u{0}\u{0}WEBPVP8 "), .webp),
        (bytes([], "%PDF-1.7"), .pdf),
        (bytes([0x49, 0x49, 0x2A, 0x00]), .tiff),
        (bytes([0x4D, 0x4D, 0x00, 0x2A]), .tiff),
        (bytes([0x00, 0x00, 0x00, 0x18], "ftypheic"), .heic),
        (bytes([], "BM"), .bmp),
        (bytes([0x00, 0x00, 0x01, 0x00, 0x01, 0x00]), .ico),
    ])
    func detectsFormat(_ data: Data, _ expected: MediaFormat) {
        #expect(MediaFormat.detect(data) == expected)
    }

    @Test func ignoresOtherData() {
        #expect(MediaFormat.detect(Data("# README".utf8)) == nil)
        #expect(MediaFormat.detect(Data()) == nil)
        // MP4 video uses the same container as HEIC but another brand.
        #expect(MediaFormat.detect(Self.bytes([0x00, 0x00, 0x00, 0x18], "ftypisom")) == nil)
        // "BM" at the start of a short text is not a bitmap.
        #expect(MediaFormat.detect(Data("BMW".utf8)) == nil)
    }
}
