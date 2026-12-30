import AppKit
import ApplicationServices
import SirchrCore

final class PasteboardMonitor {
    var ignoreChangeCount = -1
    var onBlocked: ((Bool) -> Void)?

    private let history: ClipboardHistoryStore
    private var timer: Timer?
    private var lastChangeCount: Int
    private var lastForeign: ClipboardSourceApp?
    private let labelFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy-MM-dd a h.mm.ss"
        return formatter
    }()

    init(history: ClipboardHistoryStore) {
        self.history = history
        lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        ingestIfNeeded()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.ingestIfNeeded()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func ingestIfNeeded() {
        let frontmost = Self.readFrontmostApp()
        lastForeign = ClipboardSource.updatedLastForeign(
            frontmost: frontmost,
            ownBundleIDs: Self.ownBundleIDs,
            previous: lastForeign
        )
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        if count == ignoreChangeCount || count == lastChangeCount {
            lastChangeCount = count
            return
        }
        lastChangeCount = count
        if isDenied(pasteboard) {
            onBlocked?(true)
            return
        }
        onBlocked?(false)
        let types = (pasteboard.types ?? []).map(\.rawValue)
        if PasteboardPrivacy.shouldSkipRecording(types: types) {
            return
        }
        guard let captured = capture(pasteboard) else { return }
        let source = ClipboardSource.recordedSource(
            frontmost: frontmost,
            ownBundleIDs: Self.ownBundleIDs,
            lastForeign: lastForeign
        )
        switch captured {
        case .text(let text):
            try? history.addText(text, sourceApp: source?.name, sourceBundleID: source?.bundleID)
        case .image(let payload):
            try? history.addImage(payload, sourceApp: source?.name, sourceBundleID: source?.bundleID)
        case .files(let paths):
            _ = try? history.addFiles(paths, sourceApp: source?.name, sourceBundleID: source?.bundleID)
        }
    }

    private func isDenied(_ pasteboard: NSPasteboard) -> Bool {
        if #available(macOS 15.4, *) {
            return pasteboard.accessBehavior == .alwaysDeny
        }
        return false
    }

    private func capture(_ pasteboard: NSPasteboard) -> Captured? {
        let filePaths = FileClipboard.paths(from: pasteboard)
        if FileClipboard.prefersFiles(filePaths: filePaths) {
            return .files(filePaths)
        }
        let text = pasteboard.string(forType: .string)
        if let image = imagePayload(from: pasteboard, name: text), text == nil || Self.looksLikeImageName(text) {
            return .image(image)
        }
        if let text, !text.isEmpty {
            return .text(text)
        }
        if let image = imagePayload(from: pasteboard, name: text) {
            return .image(image)
        }
        return nil
    }

    private func imagePayload(from pasteboard: NSPasteboard, name: String?) -> ImagePayload? {
        let data = pngData(from: pasteboard)
        guard let data, data.count <= 25_000_000 else { return nil }
        let rep = NSBitmapImageRep(data: data)
        let label = Self.looksLikeImageName(name) ? name : nil
        return ImagePayload(
            data: data,
            width: rep?.pixelsWide,
            height: rep?.pixelsHigh,
            label: label ?? "스크린샷 \(labelFormatter.string(from: Date()))"
        )
    }

    private func pngData(from pasteboard: NSPasteboard) -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        guard
            let tiff = pasteboard.data(forType: .tiff),
            let rep = NSBitmapImageRep(data: tiff)
        else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    /// The only place the monitor reads the frontmost app. Name and bundle id come from that one object.
    private static func readFrontmostApp() -> ClipboardSourceApp? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return ClipboardSourceApp(name: app.localizedName, bundleID: app.bundleIdentifier)
    }

    private static var ownBundleIDs: Set<String> {
        var ids: Set<String> = ["com.sirchr.app"]
        if let own = Bundle.main.bundleIdentifier {
            ids.insert(own)
        }
        return ids
    }

    static func looksLikeImageName(_ text: String?) -> Bool {
        guard let text, !text.isEmpty, text.count <= 80, !text.contains(where: \.isNewline) else { return false }
        if text.contains("스크린샷") { return true }
        let lowered = text.lowercased()
        if lowered.contains("screenshot") || lowered.contains("screen shot") || lowered.hasPrefix("image") {
            return true
        }
        return ["png", "jpg", "jpeg", "gif", "tif", "tiff", "heic", "webp"].contains { lowered.hasSuffix(".\($0)") }
    }

    private enum Captured {
        case text(String)
        case image(ImagePayload)
        case files([String])
    }
}

enum PasteService {
    @discardableResult
    static func write(
        _ record: ClipboardRecord,
        history: ClipboardHistoryStore,
        monitor: PasteboardMonitor
    ) -> Bool {
        let pasteboard = NSPasteboard.general
        switch record.kind {
        case .text:
            guard let text = record.text else { return false }
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
        case .image:
            guard writeImage(record, history: history, pasteboard: pasteboard) else { return false }
        case .file:
            guard writeFiles(record, pasteboard: pasteboard) else { return false }
        case .unknown:
            return false
        }
        monitor.ignoreChangeCount = pasteboard.changeCount
        try? history.touch(record.id)
        return true
    }

    static func sendCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = CGKeyCode(KeyCode.v.rawValue)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    static func open(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private static func writeImage(
        _ record: ClipboardRecord,
        history: ClipboardHistoryStore,
        pasteboard: NSPasteboard
    ) -> Bool {
        guard
            let url = history.imageURL(for: record),
            let data = try? Data(contentsOf: url)
        else { return false }
        pasteboard.clearContents()
        pasteboard.setData(data, forType: .png)
        if let rep = NSBitmapImageRep(data: data), let tiff = rep.tiffRepresentation {
            pasteboard.setData(tiff, forType: .tiff)
        }
        return true
    }

    /// Writes remaining original files. Missing files are skipped. None left means failure.
    private static func writeFiles(_ record: ClipboardRecord, pasteboard: NSPasteboard) -> Bool {
        let paths = FileClipboard.existingPaths(record.filePaths ?? [])
        guard !paths.isEmpty else { return false }
        pasteboard.clearContents()
        let urls = paths.map { URL(fileURLWithPath: $0) as NSURL }
        guard pasteboard.writeObjects(urls) else { return false }
        pasteboard.setPropertyList(paths, forType: NSPasteboard.PasteboardType(FileClipboard.filenamesPasteboardType))
        return true
    }
}

enum Accessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func prompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}
