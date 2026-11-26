//
//  FileContentClassifier.swift
//  ContentKit
//

import Foundation

/// How a file should be presented.
public enum FileContentKind: Sendable, Equatable {
    /// Readable text, decoded with `encoding`.
    case text(encoding: String.Encoding)
    /// Readable markdown text (offered as raw text or rendered preview).
    case markdown(encoding: String.Encoding)
    /// An image or PDF that iOS can display; offered as preview or hex dump.
    case media(MediaFormat)
    /// Binary or otherwise unreadable data, shown as hex dump.
    case binary

    /// The text encoding for textual kinds, nil for binary content.
    public var textEncoding: String.Encoding? {
        switch self {
        case let .text(encoding), let .markdown(encoding): encoding
        case .media, .binary: nil
        }
    }
}

/// Decides whether data is an image/PDF, text, markdown or binary.
///
/// Images and PDF are recognised by their signature (see ``MediaFormat``).
/// The heuristic resembles git's own: a NUL byte in the first 8000 bytes
/// marks a file as binary. Otherwise UTF-8 (and UTF-16 with a byte order mark)
/// is accepted as text; data in an unknown 8-bit encoding is still treated as
/// text when it consists almost entirely of printable characters.
public enum FileContentClassifier {

    /// File extensions treated as markdown.
    public static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]

    /// Number of leading bytes inspected for NUL bytes (same as git).
    static let sniffLength = 8000

    /// Classifies `data`, using `fileName` to recognise markdown.
    public static func classify(_ data: Data, fileName: String) -> FileContentKind {
        if let format = MediaFormat.detect(data) { return .media(format) }
        guard let encoding = textEncoding(of: data) else { return .binary }
        let fileExtension = (fileName as NSString).pathExtension.lowercased()
        return markdownExtensions.contains(fileExtension) ? .markdown(encoding: encoding) : .text(encoding: encoding)
    }

    /// Returns the encoding that decodes `data` as readable text, or nil.
    public static func textEncoding(of data: Data) -> String.Encoding? {
        if data.isEmpty { return .utf8 }

        // UTF-16 is only accepted with a byte order mark; it contains NUL bytes.
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16) != nil ? .utf16 : nil
        }
        if data.prefix(sniffLength).contains(0) { return nil }
        if String(data: data, encoding: .utf8) != nil { return .utf8 }

        // Unknown 8-bit encoding (Latin-1, CP1252…): real text in such
        // encodings is mostly ASCII with the occasional accented character,
        // and contains (almost) no control characters.
        let sample = data.prefix(sniffLength)
        var ascii = 0
        var control = 0
        for byte in sample {
            switch byte {
            case 0x09, 0x0A, 0x0D, 0x20...0x7E: ascii += 1
            case 0x00...0x1F, 0x7F: control += 1
            default: break
            }
        }
        let total = Double(sample.count)
        return Double(ascii) / total >= 0.7 && Double(control) / total <= 0.02 ? .windowsCP1252 : nil
    }

    /// Decodes `data` as text with the given encoding.
    public static func decode(_ data: Data, encoding: String.Encoding) -> String? {
        String(data: data, encoding: encoding)
    }
}
