//
//  ImageDecoder.swift
//  gitmon
//

import UIKit
import ImageIO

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
