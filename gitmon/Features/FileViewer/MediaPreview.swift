//
//  MediaPreview.swift
//  gitmon
//
//  Native preview of images (PNG, JPEG, GIF, HEIC, WebP, BMP, TIFF, ICO) and
//  PDF documents. The "raw" alternative is the hex dump (HexView).
//

import SwiftUI
import UIKit
import ContentKit

/// Preview of a file in a format iOS can display.
struct MediaPreview: View {
    let data: Data
    let format: MediaFormat

    var body: some View {
        if format.isImage {
            ImagePreview(data: data, format: format)
        } else {
            PDFPreview(data: data)
        }
    }
}

// MARK: - Shared

/// Format, size and other facts below a preview.
struct MediaInfoBar: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.bar)
    }
}

#Preview {
    MediaPreview(data: UIImage(systemName: "photo")?.pngData() ?? Data(), format: .png)
}
