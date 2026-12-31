import Foundation

#if canImport(AppKit)
import AppKit
#endif

public enum FileClipboard {
    public static let filenamesPasteboardType = "NSFilenamesPboardType"
    public static let fileURLPasteboardType = "public.file-url"

    public static func normalizedPaths(_ paths: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in paths {
            let path = standardizedPath(raw)
            guard !path.isEmpty, path.hasPrefix("/") else { continue }
            if seen.insert(path).inserted {
                result.append(path)
            }
        }
        return result
    }

    public static func paths(fileURLStrings: [String], filenames: [String]?) -> [String] {
        let fromURLs = normalizedPaths(fileURLStrings.compactMap(path(fromFileURLString:)))
        if !fromURLs.isEmpty { return fromURLs }
        return normalizedPaths(filenames ?? [])
    }

    public static func path(fromFileURLString raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), url.isFileURL {
            return standardizedPath(url.path)
        }
        if trimmed.hasPrefix("/") {
            return standardizedPath(trimmed)
        }
        return nil
    }

    public static func displayTitle(for paths: [String]) -> String {
        let names = paths.map { URL(fileURLWithPath: $0).lastPathComponent }.filter { !$0.isEmpty }
        if names.isEmpty { return "파일" }
        return names.joined(separator: ", ")
    }

    public static func isImageFile(_ path: String) -> Bool {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        return ["png", "jpg", "jpeg", "gif", "tif", "tiff", "heic", "webp", "bmp"].contains(ext)
    }

    public static func existingPaths(_ paths: [String]) -> [String] {
        paths.filter { FileManager.default.fileExists(atPath: $0) }
    }

    public static func missingCount(_ paths: [String]) -> Int {
        paths.filter { !FileManager.default.fileExists(atPath: $0) }.count
    }

    /// File URLs win over image and text. Finder copies a `.png` name plus an icon TIFF.
    public static func prefersFiles(filePaths: [String]) -> Bool {
        !normalizedPaths(filePaths).isEmpty
    }

    private static func standardizedPath(_ raw: String) -> String {
        URL(fileURLWithPath: raw).standardizedFileURL.path
    }

    #if canImport(AppKit)
    public static func paths(from pasteboard: NSPasteboard) -> [String] {
        var fileURLStrings: [String] = []
        let fileURLType = NSPasteboard.PasteboardType(fileURLPasteboardType)
        if let items = pasteboard.pasteboardItems {
            for item in items {
                if let value = item.string(forType: fileURLType) {
                    fileURLStrings.append(value)
                }
            }
        }
        if fileURLStrings.isEmpty, let value = pasteboard.string(forType: fileURLType) {
            fileURLStrings.append(value)
        }
        let filenamesType = NSPasteboard.PasteboardType(filenamesPasteboardType)
        let filenames = pasteboard.propertyList(forType: filenamesType) as? [String]
        return paths(fileURLStrings: fileURLStrings, filenames: filenames)
    }
    #endif
}
