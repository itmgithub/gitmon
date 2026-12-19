//
//  MediaPreview.swift
//  gitmon
//
//  Native preview of images (PNG, JPEG, GIF, HEIC, WebP, BMP, TIFF, ICO) and
//  PDF documents. The "raw" alternative is the hex dump (HexView).
//

import SwiftUI
import UIKit
import PDFKit
import ImageIO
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

// MARK: - Images

/// Decodes the image off the main thread and shows it zoomable.
private struct ImagePreview: View {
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

/// A decoded (possibly animated) image and its original size.
struct DecodedImage: @unchecked Sendable {
    let image: UIImage
    let pixelWidth: Int
    let pixelHeight: Int
    let frameCount: Int

    /// Small images (icons, pixel art) are scaled without smoothing.
    var isSmall: Bool { max(pixelWidth, pixelHeight) <= 256 }
}

/// Decoding with ImageIO.
///
/// Large images are downsampled while decoding (max. 4096 px, animations
/// 1024 px and 300 frames) so that huge files cannot exhaust the memory.
nonisolated enum ImageDecoder {

    static let maxPixelSize = 4096
    static let maxAnimationPixelSize = 1024
    static let maxFrames = 300

    static func decode(_ data: Data, animate: Bool) -> DecodedImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
        let count = CGImageSourceGetCount(source)

        if animate && count > 1 {
            var frames: [UIImage] = []
            var duration: TimeInterval = 0
            for index in 0..<min(count, maxFrames) {
                guard let frame = thumbnail(source, index: index, maxPixelSize: maxAnimationPixelSize) else { continue }
                frames.append(UIImage(cgImage: frame))
                duration += frameDelay(source, index: index)
            }
            guard !frames.isEmpty, let animated = UIImage.animatedImage(with: frames, duration: duration) else { return nil }
            return DecodedImage(image: animated, pixelWidth: width, pixelHeight: height, frameCount: frames.count)
        }

        guard let image = thumbnail(source, index: 0, maxPixelSize: maxPixelSize) else { return nil }
        return DecodedImage(
            image: UIImage(cgImage: image),
            pixelWidth: width > 0 ? width : image.width,
            pixelHeight: height > 0 ? height : image.height,
            frameCount: 1
        )
    }

    /// Decodes a frame, applying the EXIF orientation and limiting its size.
    private static func thumbnail(_ source: CGImageSource, index: Int, maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    /// Display time of an animation frame (GIF or WebP), at least 20 ms like browsers.
    private static func frameDelay(_ source: CGImageSource, index: Int) -> TimeInterval {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
        let dictionary = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            ?? properties[kCGImagePropertyWebPDictionary] as? [CFString: Any]
            ?? [:]
        let delay = dictionary[kCGImagePropertyGIFUnclampedDelayTime] as? Double
            ?? dictionary[kCGImagePropertyGIFDelayTime] as? Double
            ?? dictionary[kCGImagePropertyWebPUnclampedDelayTime] as? Double
            ?? dictionary[kCGImagePropertyWebPDelayTime] as? Double
            ?? 0.1
        return max(delay, 0.02)
    }
}

/// UIScrollView based image view: pinch to zoom, double tap to zoom in/out.
/// A UIKit view is used because SwiftUI's `Image` does not play animated
/// images.
private struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage
    let prefersSharpPixels: Bool

    func makeUIView(context: Context) -> ZoomingScrollView {
        let view = ZoomingScrollView()
        view.display(image, sharpPixels: prefersSharpPixels)
        return view
    }

    func updateUIView(_ view: ZoomingScrollView, context: Context) {
        if view.imageView.image !== image {
            view.display(image, sharpPixels: prefersSharpPixels)
        }
    }
}

final class ZoomingScrollView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 10
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func display(_ image: UIImage, sharpPixels: Bool) {
        zoomScale = 1
        imageView.image = image
        imageView.layer.magnificationFilter = sharpPixels ? .nearest : .linear
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // At zoom 1 the image fills the view (aspect fit); zooming scales it.
        if zoomScale == 1 {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if zoomScale > 1 {
            setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}

// MARK: - PDF

private struct PDFPreview: View {
    let data: Data
    @State private var document: PDFDocument?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            if let document {
                PDFKitView(document: document)
                MediaInfoBar(text: [
                    "PDF",
                    L10n.tr("preview.pages", document.pageCount),
                    data.count.localizedByteCount,
                ].joined(separator: " · "))
            } else if failed {
                ContentUnavailableView(
                    L10n.tr("preview.unreadable"),
                    systemImage: "doc.badge.ellipsis",
                    description: Text(L10n.tr("preview.unreadable.message", "PDF"))
                )
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .task(id: data) {
            document = PDFDocument(data: data)
            failed = document == nil
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = document
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

// MARK: - Shared

/// Format, size and other facts below a preview.
private struct MediaInfoBar: View {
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
