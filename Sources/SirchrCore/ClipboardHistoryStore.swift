import Foundation

public struct ClipboardRecord: Codable, Equatable, Identifiable {
    public enum Kind: Equatable, Codable {
        case text
        case image
        case file
        /// A kind this version does not understand. The payload is the original JSON object.
        case unknown(Data)

        public var isUnknown: Bool {
            if case .unknown = self { return true }
            return false
        }

        public init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            switch raw {
            case "text": self = .text
            case "image": self = .image
            case "file": self = .file
            default:
                throw DecodingError.dataCorrupted(
                    .init(codingPath: decoder.codingPath, debugDescription: "unknown kind \(raw)")
                )
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text: try container.encode("text")
            case .image: try container.encode("image")
            case .file: try container.encode("file")
            case .unknown:
                throw EncodingError.invalidValue(
                    self,
                    .init(codingPath: encoder.codingPath, debugDescription: "unknown records keep their original JSON")
                )
            }
        }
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
    public var filePaths: [String]?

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
        pinnedAt: Date? = nil,
        filePaths: [String]? = nil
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
        self.filePaths = filePaths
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
        filePaths = try container.decodeIfPresent([String].self, forKey: .filePaths)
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
        try container.encodeIfPresent(filePaths, forKey: .filePaths)
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, text, imageHash, imageFile, byteCount, width, height, sourceApp, copiedAt, pinned, pinnedAt
        case filePaths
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
        try HistoryStorage.prepareDirectory(directory)
        try HistoryStorage.prepareDirectory(imagesDirectory)
        loadFromDisk()
        HistoryStorage.repair(directory: directory, imagesDirectory: imagesDirectory, indexURL: indexURL)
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
            copiedAt: date,
            pinned: false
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
        do {
            try insert(record)
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        return record
    }

    public func addFiles(
        _ paths: [String],
        sourceApp: String?,
        at date: Date = Date(),
        id: UUID = UUID()
    ) throws -> ClipboardRecord {
        let cleaned = FileClipboard.normalizedPaths(paths)
        guard !cleaned.isEmpty else {
            throw StoreError.emptyFiles
        }
        if let existing = records.first(where: { $0.kind == .file && $0.filePaths == cleaned }) {
            return try promote(existing, sourceApp: sourceApp, label: nil, at: date)
        }
        let record = ClipboardRecord(
            id: id,
            kind: .file,
            text: FileClipboard.displayTitle(for: cleaned),
            imageHash: nil,
            imageFile: nil,
            byteCount: cleaned.count,
            width: nil,
            height: nil,
            sourceApp: sourceApp,
            copiedAt: date,
            pinned: false,
            filePaths: cleaned
        )
        try insert(record)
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

    public func setPinned(_ pinned: Bool, id: UUID, at date: Date = Date()) throws {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        guard records[index].pinned != pinned else { return }
        let previous = records
        records[index].pinned = pinned
        records[index].pinnedAt = pinned ? Self.storagePrecision(date) : nil
        let trimmed = Self.keepingCapacity(records)
        let kept = Set(trimmed.map(\.id))
        let removed = records.filter { !kept.contains($0.id) }
        records = trimmed
        do {
            try persist()
        } catch {
            records = previous
            throw error
        }
        removed.forEach(deleteImage)
        onChange?()
    }

    public func togglePin(id: UUID) throws {
        guard let record = records.first(where: { $0.id == id }) else { return }
        try setPinned(!record.pinned, id: id)
    }

    /// Removes unpinned records. Pinned records stay, including across relaunch.
    public func clearUnpinned() throws {
        let previous = records
        let removed = records.filter { !$0.pinned }
        guard !removed.isEmpty else { return }
        records = records.filter(\.pinned)
        do {
            try persist()
        } catch {
            records = previous
            throw error
        }
        removed.forEach(deleteImage)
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
        next = Self.keepingCapacity(next)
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
        let data = try encodedHistory()
        try HistoryStorage.write(data, to: indexURL)
        HistoryStorage.restrictDirectory(directory)
        HistoryStorage.restrictDirectory(imagesDirectory)
    }

    private func encodedHistory() throws -> Data {
        var items: [Any] = []
        for record in records {
            if case .unknown(let original) = record.kind {
                items.append(try unknownObject(record, original: original))
            } else {
                let data = try encoder.encode(record)
                items.append(try JSONSerialization.jsonObject(with: data))
            }
        }
        let root: [String: Any] = ["records": items]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    /// Keep unknown fields, and write back the common fields the store may have changed.
    private func unknownObject(_ record: ClipboardRecord, original: Data) throws -> [String: Any] {
        guard var object = try JSONSerialization.jsonObject(with: original) as? [String: Any] else {
            throw StoreError.unreadableHistory
        }
        object["id"] = record.id.uuidString
        object["copiedAt"] = Self.milliseconds(record.copiedAt)
        object["pinned"] = record.pinned
        if record.pinned, let pinnedAt = record.pinnedAt {
            object["pinnedAt"] = Self.milliseconds(pinnedAt)
        } else {
            object.removeValue(forKey: "pinnedAt")
        }
        return object
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: indexURL.path) else {
            records = []
            return
        }
        guard
            let data = try? Data(contentsOf: indexURL),
            let loaded = decodeHistory(data)
        else {
            records = []
            preserveUnreadableIndex()
            return
        }
        records = Self.keepingCapacity(loaded)
    }

    /// Unknown kinds become records in the same array. Missing common fields are dropped.
    /// Any other decode failure still makes the file unreadable.
    private func decodeHistory(_ data: Data) -> [ClipboardRecord]? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let rawRecords = root["records"] as? [Any]
        else { return nil }
        var loaded: [ClipboardRecord] = []
        for raw in rawRecords {
            guard let object = raw as? [String: Any] else { return nil }
            if let kind = object["kind"] as? String, !Self.knownKinds.contains(kind) {
                if let record = unknownRecord(from: object) {
                    loaded.append(record)
                }
                continue
            }
            guard
                let item = try? JSONSerialization.data(withJSONObject: object),
                let record = try? decoder.decode(ClipboardRecord.self, from: item)
            else { return nil }
            loaded.append(record)
        }
        return loaded
    }

    private func unknownRecord(from object: [String: Any]) -> ClipboardRecord? {
        guard
            let idText = object["id"] as? String,
            let id = UUID(uuidString: idText),
            Self.isJSONNumber(object["copiedAt"]),
            let copiedAt = Self.date(fromJSON: object["copiedAt"]),
            let pinned = Self.optionalBool(object["pinned"]),
            let pinnedAtValue = Self.optionalDate(object["pinnedAt"]),
            let original = try? JSONSerialization.data(withJSONObject: object)
        else { return nil }
        // Missing pin fields mean unpinned. A present field with the wrong type drops the record.
        let isPinned = pinned ?? false
        let pinnedAt = isPinned ? (pinnedAtValue ?? copiedAt) : nil
        return ClipboardRecord(
            id: id,
            kind: .unknown(original),
            text: object["text"] as? String,
            imageHash: nil,
            imageFile: nil,
            byteCount: nil,
            width: nil,
            height: nil,
            sourceApp: object["sourceApp"] as? String,
            copiedAt: copiedAt,
            pinned: isPinned,
            pinnedAt: pinnedAt
        )
    }

    /// `nil` means the key is absent. A present value of the wrong type fails the whole record.
    private static func optionalBool(_ value: Any?) -> Bool?? {
        guard let value else { return .some(nil) }
        if let flag = value as? Bool { return .some(flag) }
        return nil
    }

    private static func optionalDate(_ value: Any?) -> Date?? {
        guard let value else { return .some(nil) }
        guard isJSONNumber(value), let date = date(fromJSON: value) else { return nil }
        return .some(date)
    }

    private static func isJSONNumber(_ value: Any?) -> Bool {
        guard let value else { return false }
        if value is Bool { return false }
        return value is NSNumber || value is Double || value is Int || value is Int64
    }

    private static let knownKinds: Set<String> = ["text", "image", "file"]

    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded(.towardZero))
    }

    private static func date(fromJSON value: Any?) -> Date? {
        let milliseconds: Double
        if let number = value as? Double {
            milliseconds = number
        } else if let number = value as? Int {
            milliseconds = Double(number)
        } else if let number = value as? Int64 {
            milliseconds = Double(number)
        } else if let number = value as? NSNumber {
            milliseconds = number.doubleValue
        } else {
            return nil
        }
        return Date(timeIntervalSince1970: milliseconds / 1000)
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

    public enum StoreError: Error {
        case emptyImage
        case emptyFiles
        case unreadableHistory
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
