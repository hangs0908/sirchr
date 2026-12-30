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
    public var pinned: Bool
    public var pinnedAt: Date?

    public init(
        id: UUID,
        kind: Kind,
        text: String?,
        imageHash: String?,
        imageFile: String?,
        byteCount: Int?,
        width: Int?,
        height: Int?,
        sourceApp: String?,
        copiedAt: Date,
        pinned: Bool = false,
        pinnedAt: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.imageHash = imageHash
        self.imageFile = imageFile
        self.byteCount = byteCount
        self.width = width
        self.height = height
        self.sourceApp = sourceApp
        self.copiedAt = copiedAt
        self.pinned = pinned
        self.pinnedAt = pinned ? (pinnedAt ?? copiedAt) : nil
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decode(Kind.self, forKey: .kind)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        imageHash = try container.decodeIfPresent(String.self, forKey: .imageHash)
        imageFile = try container.decodeIfPresent(String.self, forKey: .imageFile)
        byteCount = try container.decodeIfPresent(Int.self, forKey: .byteCount)
        width = try container.decodeIfPresent(Int.self, forKey: .width)
        height = try container.decodeIfPresent(Int.self, forKey: .height)
        sourceApp = try container.decodeIfPresent(String.self, forKey: .sourceApp)
        copiedAt = try container.decode(Date.self, forKey: .copiedAt)
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        if pinned {
            pinnedAt = try container.decodeIfPresent(Date.self, forKey: .pinnedAt) ?? copiedAt
        } else {
            pinnedAt = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(text, forKey: .text)
        try container.encodeIfPresent(imageHash, forKey: .imageHash)
        try container.encodeIfPresent(imageFile, forKey: .imageFile)
        try container.encodeIfPresent(byteCount, forKey: .byteCount)
        try container.encodeIfPresent(width, forKey: .width)
        try container.encodeIfPresent(height, forKey: .height)
        try container.encodeIfPresent(sourceApp, forKey: .sourceApp)
        try container.encode(copiedAt, forKey: .copiedAt)
        try container.encode(pinned, forKey: .pinned)
        try container.encodeIfPresent(pinnedAt, forKey: .pinnedAt)
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, text, imageHash, imageFile, byteCount, width, height, sourceApp, copiedAt, pinned, pinnedAt
    }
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
    /// Texts larger than this UTF-8 byte count are not stored. The limit is inclusive.
    public static let maxTextUTF8Bytes = 1_048_576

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
    private let writeQueue = DispatchQueue(label: "sirchr.history-write", qos: .utility)
    private let writeQueueKey = DispatchSpecificKey<UInt8>()
    private let writeLock = NSLock()
    private var pendingSnapshot: [ClipboardRecord]?
    private var pendingImageDeletes: [ClipboardRecord] = []
    private var writeScheduled = false

    public init(directory: URL) throws {
        self.directory = directory
        indexURL = directory.appendingPathComponent("history.json")
        imagesDirectory = directory.appendingPathComponent("images", isDirectory: true)
        writeQueue.setSpecific(key: writeQueueKey, value: 1)
        try HistoryStorage.prepareDirectory(directory)
        try HistoryStorage.prepareDirectory(imagesDirectory)
        loadFromDisk()
        HistoryStorage.repair(directory: directory, imagesDirectory: imagesDirectory, indexURL: indexURL)
    }

    deinit {
        flush()
    }

    /// Writes any queued `history.json` snapshot and waits until the serial write queue is idle.
    public func flush() {
        if DispatchQueue.getSpecific(key: writeQueueKey) != nil {
            drainWrites()
            return
        }
        writeQueue.sync {
            drainWrites()
        }
    }

    public func addText(
        _ text: String,
        sourceApp: String?,
        at date: Date = Date(),
        id: UUID = UUID()
    ) throws -> ClipboardRecord {
        let byteCount = text.utf8.count
        guard byteCount <= Self.maxTextUTF8Bytes else {
            throw StoreError.textTooLarge
        }
        if let existing = records.first(where: { $0.kind == .text && $0.text == text }) {
            return try promote(existing, sourceApp: sourceApp, label: nil, at: date)
        }
        let record = ClipboardRecord(
            id: id,
            kind: .text,
            text: text,
            imageHash: nil,
            imageFile: nil,
            byteCount: byteCount,
            width: nil,
            height: nil,
            sourceApp: sourceApp,
            copiedAt: date,
            pinned: false
        )
        insert(record)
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
        let filename = HistoryStorage.imageFileName(for: id)
        let url = imagesDirectory.appendingPathComponent(filename)
        try HistoryStorage.write(image.data, to: url)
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
            copiedAt: date,
            pinned: false
        )
        insert(record)
        return record
    }

    public func remove(id: UUID) throws {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        let removed = records.remove(at: index)
        persist(removing: [removed])
        onChange?()
    }

    public func setPinned(_ pinned: Bool, id: UUID, at date: Date = Date()) throws {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        guard records[index].pinned != pinned else { return }
        records[index].pinned = pinned
        records[index].pinnedAt = pinned ? Self.storagePrecision(date) : nil
        let trimmed = Self.keepingCapacity(records)
        let kept = Set(trimmed.map(\.id))
        let removed = records.filter { !kept.contains($0.id) }
        records = trimmed
        persist(removing: removed)
        onChange?()
    }

    public func togglePin(id: UUID) throws {
        guard let record = records.first(where: { $0.id == id }) else { return }
        try setPinned(!record.pinned, id: id)
    }

    /// Removes unpinned records. Pinned records stay, including across relaunch.
    public func clearUnpinned() throws {
        let removed = records.filter { !$0.pinned }
        guard !removed.isEmpty else { return }
        records = records.filter(\.pinned)
        persist(removing: removed)
        onChange?()
    }

    public var hasUnpinnedRecords: Bool {
        records.contains { !$0.pinned }
    }

    public func touch(_ id: UUID, at date: Date = Date()) throws {
        guard let existing = records.first(where: { $0.id == id }) else { return }
        _ = try promote(existing, sourceApp: existing.sourceApp, label: nil, at: date)
    }

    public func imageURL(for record: ClipboardRecord) -> URL? {
        guard let name = record.imageFile, HistoryStorage.isStoredImageFileName(name) else { return nil }
        let url = imagesDirectory.appendingPathComponent(name)
        let imagesPath = imagesDirectory.standardizedFileURL.path
        let filePath = url.standardizedFileURL.path
        let prefix = imagesPath.hasSuffix("/") ? imagesPath : imagesPath + "/"
        guard filePath.hasPrefix(prefix) else { return nil }
        return url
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
        records.removeAll { $0.id == record.id }
        records.insert(updated, at: 0)
        persist()
        onChange?()
        return updated
    }

    private func insert(_ record: ClipboardRecord) {
        var next = records
        next.insert(record, at: 0)
        next = Self.keepingCapacity(next)
        let kept = Set(next.map(\.id))
        let removed = records.filter { !kept.contains($0.id) }
        records = next
        persist(removing: removed)
        onChange?()
    }

    private func persist(removing images: [ClipboardRecord] = []) {
        writeLock.lock()
        pendingSnapshot = records
        pendingImageDeletes.append(contentsOf: images)
        let shouldSchedule = !writeScheduled
        if shouldSchedule {
            writeScheduled = true
        }
        writeLock.unlock()
        guard shouldSchedule else { return }
        writeQueue.async { [weak self] in
            self?.drainWrites()
        }
    }

    private func drainWrites() {
        while true {
            writeLock.lock()
            guard let snapshot = pendingSnapshot else {
                writeScheduled = false
                writeLock.unlock()
                return
            }
            pendingSnapshot = nil
            let deletes = pendingImageDeletes
            pendingImageDeletes = []
            writeLock.unlock()

            var wrote = false
            if let data = try? encoder.encode(Snapshot(records: snapshot)) {
                do {
                    try HistoryStorage.write(data, to: indexURL)
                    HistoryStorage.restrictDirectory(directory)
                    HistoryStorage.restrictDirectory(imagesDirectory)
                    wrote = true
                } catch {
                    wrote = false
                }
            }
            if wrote {
                deletes.forEach(deleteImage)
            } else {
                writeLock.lock()
                let newer = pendingSnapshot != nil
                pendingImageDeletes.insert(contentsOf: deletes, at: 0)
                if pendingSnapshot == nil {
                    pendingSnapshot = snapshot
                }
                writeScheduled = newer
                writeLock.unlock()
                if newer {
                    writeQueue.async { [weak self] in
                        self?.drainWrites()
                    }
                }
                return
            }
        }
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
        records = Self.keepingCapacity(snapshot.records)
    }

    /// JSON history stores dates as milliseconds since 1970.
    static func storagePrecision(_ date: Date) -> Date {
        let milliseconds = (date.timeIntervalSince1970 * 1000).rounded(.towardZero)
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }

    /// Unpinned items stay newest-first and are capped at `capacity`.
    /// Pinned items are kept even when that would exceed the cap.
    static func keepingCapacity(_ records: [ClipboardRecord]) -> [ClipboardRecord] {
        var unpinned = 0
        return records.filter { record in
            if record.pinned { return true }
            unpinned += 1
            return unpinned <= capacity
        }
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
        HistoryStorage.restrictFile(destination)
    }

    private func deleteImage(_ record: ClipboardRecord) {
        guard let url = imageURL(for: record) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    public enum StoreError: Error, Equatable {
        case emptyImage
        case textTooLarge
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
