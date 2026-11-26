//
//  MediaFormat.swift
//  ContentKit
//

import Foundation

/// File formats iOS can display natively (images and PDF).
///
/// Formats are recognised by their signature ("magic bytes") instead of the
/// file extension, so a misnamed file is still shown correctly and a text
/// file called `logo.png` is not mistaken for an image.
public enum MediaFormat: String, Sendable, CaseIterable {
    case png
    case jpeg
    case gif
    case heic
    case webp
    case bmp
    case tiff
    case ico
    case pdf

    /// `true` for images, `false` for documents (PDF).
    public var isImage: Bool { self != .pdf }

    /// Short display name, e.g. "PNG".
    public var displayName: String {
        switch self {
        case .jpeg: "JPEG"
        case .heic: "HEIC"
        case .webp: "WebP"
        default: rawValue.uppercased()
        }
    }

    /// Detects the format of `data`; nil when it is none of the supported formats.
    public static func detect(_ data: Data) -> MediaFormat? {
        let bytes = [UInt8](data.prefix(16))
        func starts(_ signature: [UInt8], at offset: Int = 0) -> Bool {
            bytes.count >= offset + signature.count && Array(bytes[offset..<offset + signature.count]) == signature
        }
        func ascii(_ text: String) -> [UInt8] { Array(text.utf8) }

        if starts([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if starts([0xFF, 0xD8, 0xFF]) { return .jpeg }
        if starts(ascii("GIF87a")) || starts(ascii("GIF89a")) { return .gif }
        if starts(ascii("RIFF")) && starts(ascii("WEBP"), at: 8) { return .webp }
        if starts(ascii("%PDF-")) { return .pdf }
        if starts([0x49, 0x49, 0x2A, 0x00]) || starts([0x4D, 0x4D, 0x00, 0x2A]) { return .tiff }
        if starts(ascii("ftyp"), at: 4) {
            // ISO base media file: HEIF/HEIC images (not MP4 videos).
            let brand = String(decoding: bytes.count >= 12 ? bytes[8..<12] : [], as: UTF8.self)
            if ["heic", "heix", "hevc", "heim", "heis", "mif1", "msf1", "avif"].contains(brand) { return .heic }
            return nil
        }
        if starts(ascii("BM")) && data.count > 26 { return .bmp }
        if starts([0x00, 0x00, 0x01, 0x00]) && data.count > 22 { return .ico }
        return nil
    }
}
