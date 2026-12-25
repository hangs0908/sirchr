import Foundation

public enum ClipboardImageSizing {
    public static let defaultByteLimit = 32 * 1024 * 1024
    public static let bytesPerPixel = 4

    public static func maxPixelSize(pointWidth: Double, pointHeight: Double, backingScale: Double) -> Int {
        let scale = backingScale > 0 ? backingScale : 1
        let longest = max(pointWidth, pointHeight) * scale
        guard longest.isFinite, longest > 0 else { return 1 }
        return max(1, Int(longest.rounded(.up)))
    }

    public static func decodedByteCost(pixelWidth: Int, pixelHeight: Int, bytesPerPixel: Int = bytesPerPixel) -> Int {
        guard pixelWidth > 0, pixelHeight > 0, bytesPerPixel > 0 else { return 0 }
        let (pixels, pixelOverflow) = pixelWidth.multipliedReportingOverflow(by: pixelHeight)
        if pixelOverflow { return Int.max }
        let (bytes, byteOverflow) = pixels.multipliedReportingOverflow(by: bytesPerPixel)
        if byteOverflow { return Int.max }
        return bytes
    }

    public static func cacheKey(path: String, maxPixelSize: Int) -> String {
        "\(path)#\(maxPixelSize)"
    }
}

public final class ByteCostLRUCache<Value>: @unchecked Sendable {
    private struct Entry {
        var value: Value
        var cost: Int
    }

    public let byteLimit: Int
    private let lock = NSLock()
    private var storedTotalCost = 0
    private var entries: [String: Entry] = [:]
    private var order: [String] = []

    public init(byteLimit: Int) {
        self.byteLimit = max(0, byteLimit)
    }

    public var totalCost: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedTotalCost
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }

    public func value(forKey key: String) -> Value? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[key] else { return nil }
        touch(key)
        return entry.value
    }

    public func setValue(_ value: Value, forKey key: String, cost: Int) {
        lock.lock()
        defer { lock.unlock() }
        let cost = max(0, cost)
        // A replacement that cannot fit keeps the current entry.
        guard cost <= byteLimit else { return }
        if entries[key] != nil {
            removeValueLocked(forKey: key)
        }
        evict(untilFree: cost)
        entries[key] = Entry(value: value, cost: cost)
        order.append(key)
        storedTotalCost += cost
    }

    public func removeValue(forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        removeValueLocked(forKey: key)
    }

    public func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
        order.removeAll()
        storedTotalCost = 0
    }

    private func touch(_ key: String) {
        guard let index = order.firstIndex(of: key) else { return }
        order.remove(at: index)
        order.append(key)
    }

    private func removeValueLocked(forKey key: String) {
        guard let entry = entries.removeValue(forKey: key) else { return }
        storedTotalCost -= entry.cost
        if let index = order.firstIndex(of: key) {
            order.remove(at: index)
        }
    }

    private func evict(untilFree cost: Int) {
        while storedTotalCost + cost > byteLimit, let oldest = order.first {
            removeValueLocked(forKey: oldest)
        }
    }
}
