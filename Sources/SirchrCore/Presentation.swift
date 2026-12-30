import Foundation

public enum FooterPrimary: Equatable {
    case none
    case copy
    case open
}

public enum FooterEscape: Equatable {
    case close
    case clearQuery
}

public struct FooterModel: Equatable {
    public var primary: FooterPrimary
    public var showsPaste: Bool
    public var showsMove: Bool
    public var showsDelete: Bool
    public var showsPin: Bool
    public var pinActive: Bool
    public var showsTypingHint: Bool
    public var escape: FooterEscape
}

public enum FooterBuilder {
    public static func make(query: String, hit: SearchHit?, resultEmpty: Bool) -> FooterModel {
        let queryEmpty = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !queryEmpty && resultEmpty {
            return FooterModel(
                primary: .none,
                showsPaste: false,
                showsMove: false,
                showsDelete: false,
                showsPin: false,
                pinActive: false,
                showsTypingHint: false,
                escape: .clearQuery
            )
        }
        guard let hit else {
            return FooterModel(
                primary: .none,
                showsPaste: false,
                showsMove: false,
                showsDelete: false,
                showsPin: false,
                pinActive: false,
                showsTypingHint: false,
                escape: queryEmpty ? .close : .clearQuery
            )
        }
        switch hit {
        case .clipboard(let record):
            return FooterModel(
                primary: .copy,
                showsPaste: true,
                showsMove: true,
                showsDelete: queryEmpty,
                showsPin: queryEmpty,
                pinActive: record.pinned,
                showsTypingHint: queryEmpty,
                escape: queryEmpty ? .close : .clearQuery
            )
        case .app, .settings:
            return FooterModel(
                primary: .open,
                showsPaste: false,
                showsMove: true,
                showsDelete: false,
                showsPin: false,
                pinActive: false,
                showsTypingHint: false,
                escape: queryEmpty ? .close : .clearQuery
            )
        }
    }
}

public enum ClipboardPresentation {
    public static func kindLabel(for record: ClipboardRecord) -> String {
        switch record.kind {
        case .image:
            return "이미지"
        case .file:
            return "파일"
        case .text:
            if let text = record.text, isLink(text) { return "링크" }
            return "텍스트"
        case .unknown:
            return ""
        }
    }

    public static func isLink(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(where: \.isNewline) { return false }
        return trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
    }

    public static func sourceLine(_ sourceApp: String?) -> String? {
        guard let sourceApp, !sourceApp.isEmpty else { return nil }
        return "\(sourceApp)에서 복사"
    }
}

public enum RelativeTime {
    public static func korean(from date: Date, now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 45 { return "방금" }
        if seconds < 3_600 {
            return "\(max(1, Int(seconds / 60)))분 전"
        }
        if seconds < 86_400 {
            return "\(max(1, Int(seconds / 3_600)))시간 전"
        }
        return "\(max(1, Int(seconds / 86_400)))일 전"
    }
}

public enum ByteCountFormat {
    public static func fileSize(_ bytes: Int) -> String {
        if bytes < 1_000 { return "\(bytes)B" }
        if bytes < 1_000_000 {
            return String(format: "%.0fKB", Double(bytes) / 1_000)
        }
        let megabytes = Double(bytes) / 1_000_000
        if megabytes < 10 {
            return String(format: "%.1fMB", megabytes)
        }
        return String(format: "%.0fMB", megabytes)
    }
}
