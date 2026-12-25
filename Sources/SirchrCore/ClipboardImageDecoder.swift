import Foundation

#if canImport(ImageIO)
import CoreGraphics
import ImageIO

public struct ClipboardDecodedImage: Sendable {
    public var cgImage: CGImage
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var byteCost: Int

    public init(cgImage: CGImage, pixelWidth: Int, pixelHeight: Int, byteCost: Int) {
        self.cgImage = cgImage
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.byteCost = byteCost
    }
}

public enum ClipboardImageDecoder {
    public static let decodeQueue = DispatchQueue(
        label: "sirchr.clipboard-image-decode",
        qos: .userInitiated
    )

    public static func thumbnail(at url: URL, maxPixelSize: Int) -> ClipboardDecodedImage? {
        guard let stored = StoredImageFile.read(at: url) else { return nil }
        return thumbnail(data: stored.data, maxPixelSize: maxPixelSize)
    }

    public static func thumbnail(data: Data, maxPixelSize: Int) -> ClipboardDecodedImage? {
        let maxPixelSize = max(1, maxPixelSize)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        return ClipboardDecodedImage(
            cgImage: image,
            pixelWidth: width,
            pixelHeight: height,
            byteCost: ClipboardImageSizing.decodedByteCost(pixelWidth: width, pixelHeight: height)
        )
    }

    public static func thumbnailOffMain(at url: URL, maxPixelSize: Int) async -> ClipboardDecodedImage? {
        await withCheckedContinuation { continuation in
            decodeQueue.async {
                assert(!Thread.isMainThread)
                continuation.resume(returning: thumbnail(at: url, maxPixelSize: maxPixelSize))
            }
        }
    }

    public static func thumbnailOffMain(data: Data, maxPixelSize: Int) async -> ClipboardDecodedImage? {
        await withCheckedContinuation { continuation in
            decodeQueue.async {
                assert(!Thread.isMainThread)
                continuation.resume(returning: thumbnail(data: data, maxPixelSize: maxPixelSize))
            }
        }
    }
}
#endif
