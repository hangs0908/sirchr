import AppKit
import SirchrCore
import SwiftUI

struct DiskImage: NSViewRepresentable {
    var url: URL?
    var label: String

    func makeNSView(context: Context) -> FittedImageView {
        let view = FittedImageView()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        configure(view)
        return view
    }

    func updateNSView(_ view: FittedImageView, context: Context) {
        configure(view)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: FittedImageView,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        guard width.isFinite, height.isFinite else { return nil }
        return CGSize(width: width, height: height)
    }

    private func configure(_ view: FittedImageView) {
        view.setAccessibilityLabel(label)
        view.imageURL = url
    }
}

private enum DiskImageCache {
    private static let images = ByteCostLRUCache<NSImage>(byteLimit: ClipboardImageSizing.defaultByteLimit)
    private static var inflight: [String: [(NSImage?) -> Void]] = [:]

    static func cached(url: URL, maxPixelSize: Int) -> NSImage? {
        images.value(forKey: ClipboardImageSizing.cacheKey(path: url.path, maxPixelSize: maxPixelSize))
    }

    static func load(url: URL, maxPixelSize: Int, completion: @escaping (NSImage?) -> Void) {
        let key = ClipboardImageSizing.cacheKey(path: url.path, maxPixelSize: maxPixelSize)
        if let cached = images.value(forKey: key) {
            completion(cached)
            return
        }
        if inflight[key] != nil {
            inflight[key, default: []].append(completion)
            return
        }
        inflight[key] = [completion]
        Task {
            let decoded = await ClipboardImageDecoder.thumbnailOffMain(at: url, maxPixelSize: maxPixelSize)
            let image = decoded.map(Self.nsImage(from:))
            await MainActor.run {
                if let image, let decoded {
                    images.setValue(image, forKey: key, cost: decoded.byteCost)
                }
                let waiters = inflight.removeValue(forKey: key) ?? []
                waiters.forEach { $0(image) }
            }
        }
    }

    private static func nsImage(from decoded: ClipboardDecodedImage) -> NSImage {
        let image = NSImage(
            cgImage: decoded.cgImage,
            size: NSSize(width: decoded.pixelWidth, height: decoded.pixelHeight)
        )
        image.isTemplate = false
        return image
    }
}

final class FittedImageView: NSView {
    var image: NSImage? {
        didSet { needsDisplay = true }
    }

    var imageURL: URL? {
        didSet {
            if imageURL != oldValue {
                image = nil
                loadedKey = nil
                requestGeneration += 1
                reloadIfPossible()
            }
        }
    }

    private var loadedKey: String?
    private var requestGeneration = 0

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        reloadIfPossible()
    }

    override func layout() {
        super.layout()
        reloadIfPossible()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let fitted = Self.fittedRect(imageSize: image.size, in: bounds)
        image.draw(
            in: fitted,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: nil
        )
    }

    private func reloadIfPossible() {
        guard let url = imageURL else {
            image = nil
            loadedKey = nil
            return
        }
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = Double(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        let maxPixelSize = ClipboardImageSizing.maxPixelSize(
            pointWidth: Double(bounds.width),
            pointHeight: Double(bounds.height),
            backingScale: scale
        )
        let key = ClipboardImageSizing.cacheKey(path: url.path, maxPixelSize: maxPixelSize)
        if loadedKey == key { return }
        if let cached = DiskImageCache.cached(url: url, maxPixelSize: maxPixelSize) {
            loadedKey = key
            image = cached
            return
        }
        image = nil
        loadedKey = key
        requestGeneration += 1
        let generation = requestGeneration
        DiskImageCache.load(url: url, maxPixelSize: maxPixelSize) { [weak self] loaded in
            guard let self, self.requestGeneration == generation, self.imageURL == url else { return }
            self.image = loaded
        }
    }

    private static func fittedRect(imageSize: NSSize, in bounds: NSRect) -> NSRect {
        guard imageSize.width > 0, imageSize.height > 0, bounds.width > 0, bounds.height > 0 else {
            return .zero
        }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
        return NSRect(origin: origin, size: size)
    }
}
