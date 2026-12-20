import Foundation

public struct ClipboardRecord: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable {
        case text
        case image
    }

    public var id: UUID
    public var kind: Kind
    public var text: String?
    public var imageHash: String?
    public var imageFile: String?
    public var byteCount: Int?
    public var width: Int?
    public var height: Int?
    public var sourceApp: String?
    public var copiedAt: Date
}

public struct ImagePayload {
    public var data: Data
    public var width: Int?
    public var height: Int?
    public var label: String?

    public init(data: Data, width: Int?, height: Int?, label: String?) {
        self.data = data
        self.width = width
        self.height = height
        self.label = label
    }
}

public final class ClipboardHistoryStore {
    public static let capacity = 50

    public private(set) var records: [ClipboardRecord] = []
    public var onChange: (() -> Void)?

    public let directory: URL
    private let indexURL: URL
    private let imagesDirectory: URL
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }()

    public init(directory: URL) throws {
        self.directory = directory
        indexURL = directory.appendingPathComponent("history.json")
        imagesDirectory = directory.appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        loadFromDisk()
    }

    public func addText(
        _ text: String,
        sourceApp: String?,
        at date: Date = Date(),
        id: UUID = UUID()
    ) throws -> ClipboardRecord {
        if let existing = records.first(where: { $0.kind == .text && $0.text == text }) {
            return try promote(existing, sourceApp: sourceApp, label: nil, at: date)
        }
        let record = ClipboardRecord(
            id: id,
            kind: .text,
            text: text,
            imageHash: nil,
            imageFile: nil,
            byteCount: text.utf8.count,
            width: nil,
            height: nil,
            sourceApp: sourceApp,
            copiedAt: date
        )
        try insert(record)
        return record
    }

    public func addImage(
        _ image: ImagePayload,
        sourceApp: String?,
        at date: Date = Date(),
        id: UUID = UUID()
    ) throws -> ClipboardRecord {
        guard !image.data.isEmpty else {
            throw StoreError.emptyImage
        }
        let hash = Fingerprint.of(image.data)
        if let existing = records.first(where: { $0.kind == .image && $0.imageHash == hash }) {
            return try promote(existing, sourceApp: sourceApp, label: image.label, at: date)
        }
        let filename = "\(id.uuidString).bin"
        let url = imagesDirectory.appendingPathComponent(filename)
        try image.data.write(to: url, options: .atomic)
        let record = ClipboardRecord(
            id: id,
            kind: .image,
            text: image.label,
            imageHash: hash,
            imageFile: filename,
            byteCount: image.data.count,
            width: image.width,
            height: image.height,
            sourceApp: sourceApp,
            copiedAt: date
        )
        do {
            try insert(record)
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        return record
    }

    public func remove(id: UUID) throws {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        let removed = records.remove(at: index)
        do {
            try persist()
        } catch {
            records.insert(removed, at: index)
            throw error
        }
        deleteImage(removed)
        onChange?()
    }

    public func touch(_ id: UUID, at date: Date = Date()) throws {
        guard let existing = records.first(where: { $0.id == id }) else { return }
        _ = try promote(existing, sourceApp: existing.sourceApp, label: nil, at: date)
    }

    public func imageURL(for record: ClipboardRecord) -> URL? {
        guard let name = record.imageFile else { return nil }
        return imagesDirectory.appendingPathComponent(name)
    }

    private func promote(
        _ record: ClipboardRecord,
        sourceApp: String?,
        label: String?,
        at date: Date
    ) throws -> ClipboardRecord {
        var updated = record
        updated.copiedAt = date
        if let sourceApp {
            updated.sourceApp = sourceApp
        }
        if let label {
            updated.text = label
        }
        let previous = records
        records.removeAll { $0.id == record.id }
        records.insert(updated, at: 0)
        do {
            try persist()
        } catch {
            records = previous
            throw error
        }
        onChange?()
        return updated
    }

    private func insert(_ record: ClipboardRecord) throws {
        let previous = records
        var next = records
        next.insert(record, at: 0)
        if next.count > Self.capacity {
            next = Array(next.prefix(Self.capacity))
        }
        let kept = Set(next.map(\.id))
        let removed = previous.filter { !kept.contains($0.id) }
        records = next
        do {
            try persist()
        } catch {
            records = previous
            throw error
        }
        removed.forEach(deleteImage)
        onChange?()
    }

    private func persist() throws {
        let data = try encoder.encode(Snapshot(records: records))
        try data.write(to: indexURL, options: .atomic)
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: indexURL.path) else {
            records = []
            return
        }
        guard
            let data = try? Data(contentsOf: indexURL),
            let snapshot = try? decoder.decode(Snapshot.self, from: data)
        else {
            records = []
            preserveUnreadableIndex()
            return
        }
        records = Array(snapshot.records.prefix(Self.capacity))
    }

    private func preserveUnreadableIndex() {
        let manager = FileManager.default
        var destination = directory.appendingPathComponent("history.json.unreadable")
        var suffix = 2
        while manager.fileExists(atPath: destination.path) {
            destination = directory.appendingPathComponent("history.json.unreadable-\(suffix)")
            suffix += 1
        }
        try? manager.moveItem(at: indexURL, to: destination)
    }

    private func deleteImage(_ record: ClipboardRecord) {
        guard let url = imageURL(for: record) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    public enum StoreError: Error {
        case emptyImage
    }

    private struct Snapshot: Codable {
        var records: [ClipboardRecord]
    }
}

public enum Fingerprint {
    public static func of(_ data: Data) -> String {
        var high: UInt64 = 14_695_981_039_346_656_037
        var low: UInt64 = 10_995_116_282_111
        for byte in data {
            high ^= UInt64(byte)
            high &*= 1_099_511_628_211
            low ^= UInt64(byte)
            low &*= 14_695_981_039_346_656_037
        }
        return String(format: "%016llx%016llx", high, low)
    }
}
