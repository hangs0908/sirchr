import Foundation

public struct StoredImage: Equatable {
    public var data: Data
    public var width: Int
    public var height: Int

    public init(data: Data, width: Int, height: Int) {
        self.data = data
        self.width = width
        self.height = height
    }
}

public enum StoredImageFile {
    public static func read(at url: URL) -> StoredImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return read(data)
    }

    public static func read(_ data: Data) -> StoredImage? {
        guard let size = pngSize(data) else { return nil }
        return StoredImage(data: data, width: size.width, height: size.height)
    }

    public static func pngSize(_ data: Data) -> (width: Int, height: Int)? {
        guard data.count >= 24, hasPNGSignature(data), isIHDR(data) else { return nil }
        guard
            let width = bigEndianInt(data, at: 16),
            let height = bigEndianInt(data, at: 20),
            width > 0,
            height > 0
        else { return nil }
        return (width, height)
    }

    private static let pngSignature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]

    private static func hasPNGSignature(_ data: Data) -> Bool {
        data.prefix(pngSignature.count).elementsEqual(pngSignature)
    }

    private static func isIHDR(_ data: Data) -> Bool {
        data[12..<16].elementsEqual([73, 72, 68, 82])
    }

    private static func bigEndianInt(_ data: Data, at offset: Int) -> Int? {
        guard data.count >= offset + 4 else { return nil }
        let value = data[offset..<(offset + 4)].reduce(UInt32(0)) { partial, byte in
            (partial << 8) | UInt32(byte)
        }
        return Int(value)
    }
}
