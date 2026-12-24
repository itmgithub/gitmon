//
//  ZoomableImageView.swift
//  gitmon
//

import SwiftUI
import UIKit

/// UIScrollView based image view: pinch to zoom, double tap to zoom in/out.
/// A UIKit view is used because SwiftUI's `Image` does not play animated
/// images.
struct ZoomableImageView: UIViewRepresentable {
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

#Preview {
    ZoomableImageView(image: UIImage(systemName: "photo") ?? UIImage(), prefersSharpPixels: true)
}
