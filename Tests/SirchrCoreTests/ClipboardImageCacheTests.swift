import XCTest
@testable import SirchrCore

#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif

final class ClipboardImageCacheTests: XCTestCase {
    func testThumbnailMaxPixelSizeUsesLongestSideTimesBackingScale() {
        XCTAssertEqual(
            ClipboardImageSizing.maxPixelSize(pointWidth: 28, pointHeight: 20, backingScale: 2),
            56
        )
        XCTAssertEqual(
            ClipboardImageSizing.maxPixelSize(pointWidth: 28, pointHeight: 20, backingScale: 1),
            28
        )
        XCTAssertEqual(
            ClipboardImageSizing.maxPixelSize(pointWidth: 407, pointHeight: 347, backingScale: 2),
            814
        )
        XCTAssertEqual(
            ClipboardImageSizing.maxPixelSize(pointWidth: 0, pointHeight: 0, backingScale: 2),
            1
        )
    }

    func testDecodedByteCostUsesPixelArea() {
        XCTAssertEqual(ClipboardImageSizing.decodedByteCost(pixelWidth: 56, pixelHeight: 40), 8_960)
        XCTAssertEqual(ClipboardImageSizing.decodedByteCost(pixelWidth: 4000, pixelHeight: 4000), 64_000_000)
        XCTAssertEqual(ClipboardImageSizing.decodedByteCost(pixelWidth: 0, pixelHeight: 40), 0)
    }

    func testCacheEvictsLeastRecentlyUsedWhenByteLimitIsExceeded() {
        let cache = ByteCostLRUCache<String>(byteLimit: 100)
        cache.setValue("a", forKey: "a", cost: 40)
        cache.setValue("b", forKey: "b", cost: 40)
        XCTAssertEqual(cache.totalCost, 80)
        XCTAssertEqual(cache.value(forKey: "a"), "a")

        cache.setValue("c", forKey: "c", cost: 40)
        XCTAssertNil(cache.value(forKey: "b"))
        XCTAssertEqual(cache.value(forKey: "a"), "a")
        XCTAssertEqual(cache.value(forKey: "c"), "c")
        XCTAssertEqual(cache.totalCost, 80)
        XCTAssertLessThanOrEqual(cache.totalCost, cache.byteLimit)
    }

    func testCacheRejectsItemLargerThanTheByteLimit() {
        let cache = ByteCostLRUCache<String>(byteLimit: 50)
        cache.setValue("small", forKey: "small", cost: 20)
        cache.setValue("huge", forKey: "huge", cost: 80)
        XCTAssertEqual(cache.value(forKey: "small"), "small")
        XCTAssertNil(cache.value(forKey: "huge"))
        XCTAssertEqual(cache.totalCost, 20)
    }

    func testReplaceKeySubtractsOldCost() {
        let cache = ByteCostLRUCache<String>(byteLimit: 100)
        cache.setValue("first", forKey: "a", cost: 40)
        cache.setValue("second", forKey: "a", cost: 40)
        XCTAssertEqual(cache.value(forKey: "a"), "second")
        XCTAssertEqual(cache.count, 1)
        XCTAssertEqual(cache.totalCost, 40)

        cache.setValue("b", forKey: "b", cost: 60)
        XCTAssertEqual(cache.value(forKey: "a"), "second")
        XCTAssertEqual(cache.value(forKey: "b"), "b")
        XCTAssertEqual(cache.totalCost, 100)
    }

    func testExactFillToLimitKeepsBothItems() {
        let cache = ByteCostLRUCache<String>(byteLimit: 100)
        cache.setValue("a", forKey: "a", cost: 50)
        cache.setValue("b", forKey: "b", cost: 50)
        XCTAssertEqual(cache.value(forKey: "a"), "a")
        XCTAssertEqual(cache.value(forKey: "b"), "b")
        XCTAssertEqual(cache.count, 2)
        XCTAssertEqual(cache.totalCost, 100)
    }

    func testOversizedReplacementKeepsExistingValue() {
        let cache = ByteCostLRUCache<String>(byteLimit: 50)
        cache.setValue("keep", forKey: "k", cost: 20)
        cache.setValue("huge", forKey: "k", cost: 80)
        XCTAssertEqual(cache.value(forKey: "k"), "keep")
        XCTAssertEqual(cache.count, 1)
        XCTAssertEqual(cache.totalCost, 20)
    }

    func testRandomInsertReplaceSequenceNeverExceedsLimit() {
        var generator = SeededGenerator(seed: 0xC0FFEE)
        let cache = ByteCostLRUCache<Int>(byteLimit: 100)
        for step in 0..<400 {
            let key = "k\(generator.next() % 8)"
            let cost = Int(generator.next() % 80)
            cache.setValue(step, forKey: key, cost: cost)
            XCTAssertLessThanOrEqual(cache.totalCost, cache.byteLimit, "step \(step)")
            XCTAssertGreaterThanOrEqual(cache.totalCost, 0, "step \(step)")
            XCTAssertLessThanOrEqual(cache.count, 8, "step \(step)")
        }
    }

    #if canImport(ImageIO)
    func testDownsampledOutputPixelSizeRespectsTheMax() throws {
        let data = try pngData(width: 400, height: 240)
        let decoded = try XCTUnwrap(ClipboardImageDecoder.thumbnail(data: data, maxPixelSize: 50))
        XCTAssertLessThanOrEqual(max(decoded.pixelWidth, decoded.pixelHeight), 50)
        XCTAssertGreaterThan(decoded.pixelWidth, 0)
        XCTAssertGreaterThan(decoded.pixelHeight, 0)
        XCTAssertEqual(
            decoded.byteCost,
            ClipboardImageSizing.decodedByteCost(pixelWidth: decoded.pixelWidth, pixelHeight: decoded.pixelHeight)
        )
        XCTAssertLessThan(decoded.byteCost, ClipboardImageSizing.decodedByteCost(pixelWidth: 400, pixelHeight: 240))
    }

    func testAsyncDecodeRunsOffTheMainThread() async throws {
        XCTAssertFalse(ClipboardImageDecoder.decodeQueue === DispatchQueue.main)
        let data = try pngData(width: 120, height: 80)
        let decoded = await ClipboardImageDecoder.thumbnailOffMain(data: data, maxPixelSize: 32)
        let image = try XCTUnwrap(decoded)
        XCTAssertLessThanOrEqual(max(image.pixelWidth, image.pixelHeight), 32)

        let ranOnMain = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            ClipboardImageDecoder.decodeQueue.async {
                continuation.resume(returning: Thread.isMainThread)
            }
        }
        XCTAssertFalse(ranOnMain)
    }

    private func pngData(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try XCTUnwrap(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }
    #endif
}

private struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1
        return state
    }
}
