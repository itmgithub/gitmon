//
//  HexFormatter.swift
//  ContentKit
//

import Foundation

/// One line of a hex dump: `00000010  48 65 6C 6C 6F …  Hello…`.
public struct HexRow: Sendable, Equatable, Identifiable {
    /// Byte offset of the first byte in this row.
    public let offset: Int
    /// The bytes of this row (the last row may be shorter).
    public let bytes: [UInt8]
    /// Number of bytes a full row contains.
    public let bytesPerRow: Int

    public var id: Int { offset }

    /// Offset as 8 digit hexadecimal number.
    public var offsetText: String { String(format: "%08X", offset) }

    /// Bytes as two digit hexadecimal numbers, padded to a full row so the
    /// ASCII column lines up. An extra space separates the two halves.
    public var hexText: String {
        var parts = bytes.map { String(format: "%02X", $0) }
        parts += Array(repeating: "  ", count: max(0, bytesPerRow - bytes.count))
        let half = bytesPerRow / 2
        return parts[..<half].joined(separator: " ") + "  " + parts[half...].joined(separator: " ")
    }

    /// Printable ASCII representation; other bytes are shown as `.`.
    public var asciiText: String {
        String(bytes.map { (0x20...0x7E).contains($0) ? Character(UnicodeScalar($0)) : "." })
    }
}

/// Formats binary data as hex dump and parses edited hex text back to data.
public enum HexFormatter {

    /// Default number of bytes per row (fits an iPhone screen in portrait).
    public static let defaultBytesPerRow = 8

    /// Number of rows needed to show `byteCount` bytes.
    public static func rowCount(forByteCount byteCount: Int, bytesPerRow: Int = defaultBytesPerRow) -> Int {
        (byteCount + bytesPerRow - 1) / bytesPerRow
    }

    /// The row with the given index. Rows are created on demand, which keeps
    /// large files cheap to display in a lazy list.
    public static func row(_ index: Int, of data: Data, bytesPerRow: Int = defaultBytesPerRow) -> HexRow {
        let start = data.startIndex + index * bytesPerRow
        let end = min(start + bytesPerRow, data.endIndex)
        return HexRow(offset: index * bytesPerRow, bytes: Array(data[start..<end]), bytesPerRow: bytesPerRow)
    }

    /// Editable representation: hexadecimal byte pairs, `bytesPerRow` per line.
    ///
    /// Built directly as UTF-8 bytes, so megabytes are formatted quickly.
    public static func editableText(for data: Data, bytesPerRow: Int = defaultBytesPerRow) -> String {
        let digits = Array("0123456789ABCDEF".utf8)
        var output = [UInt8]()
        output.reserveCapacity(data.count * 3)
        for (index, byte) in data.enumerated() {
            if index > 0 {
                output.append(index % bytesPerRow == 0 ? 0x0A : 0x20) // newline or space
            }
            output.append(digits[Int(byte >> 4)])
            output.append(digits[Int(byte & 0x0F)])
        }
        return String(decoding: output, as: UTF8.self)
    }

    /// Errors while parsing hex text.
    public enum ParseError: Error, Equatable, Sendable {
        /// A character that is not a hex digit or whitespace, with its 1-based position.
        case invalidCharacter(Character, position: Int)
        /// An odd number of hex digits (a byte needs two digits).
        case oddNumberOfDigits
    }

    /// Parses hex text into data. Whitespace (including newlines) is ignored,
    /// so both `48656C6C6F` and `48 65 6C 6C 6F` are accepted.
    public static func parse(_ text: String) throws(ParseError) -> Data {
        var bytes = [UInt8]()
        bytes.reserveCapacity(text.utf8.count / 3 + 1)
        var pending: UInt8?
        // Unicode scalars instead of Characters: much faster for megabytes.
        for (offset, scalar) in text.unicodeScalars.enumerated() {
            let value: UInt8
            switch scalar.value {
            case 0x30...0x39: value = UInt8(scalar.value - 0x30)
            case 0x41...0x46: value = UInt8(scalar.value - 0x41 + 10)
            case 0x61...0x66: value = UInt8(scalar.value - 0x61 + 10)
            default:
                if scalar.properties.isWhitespace { continue }
                throw .invalidCharacter(Character(scalar), position: offset + 1)
            }
            if let high = pending {
                bytes.append(high << 4 | value)
                pending = nil
            } else {
                pending = value
            }
        }
        if pending != nil { throw .oddNumberOfDigits }
        return Data(bytes)
    }
}
