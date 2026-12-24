//
//  ImagePreview.swift
//  gitmon
//

import SwiftUI
import UIKit
import ContentKit

/// Decodes the image off the main thread and shows it zoomable.
struct ImagePreview: View {
    let data: Data
    let format: MediaFormat

    @State private var decoded: DecodedImage?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            if let decoded {
                ZoomableImageView(image: decoded.image, prefersSharpPixels: decoded.isSmall)
                    .background(Color(.secondarySystemBackground))
                MediaInfoBar(text: info(decoded))
            } else if failed {
                ContentUnavailableView(
                    L10n.tr("preview.unreadable"),
                    systemImage: "photo.badge.exclamationmark",
                    description: Text(L10n.tr("preview.unreadable.message", format.displayName))
                )
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .task(id: data) {
            let data = data
            let animate = format == .gif || format == .webp
            decoded = await Task.detached(priority: .userInitiated) {
                ImageDecoder.decode(data, animate: animate)
            }.value
            failed = decoded == nil
        }
    }

    private func info(_ image: DecodedImage) -> String {
        var parts = [format.displayName, "\(image.pixelWidth) × \(image.pixelHeight)", data.count.localizedByteCount]
        if image.frameCount > 1 {
            parts.append(L10n.tr("preview.frames", image.frameCount))
        }
        return parts.joined(separator: " · ")
    }
}

#Preview {
    ImagePreview(data: UIImage(systemName: "photo")?.pngData() ?? Data(), format: .png)
}
