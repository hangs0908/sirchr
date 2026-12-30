import Foundation

public enum TextMatch {
    public static func contains(_ text: String, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return false }
        return text.range(of: needle, options: matchOptions) != nil
    }

    public static func ranges(in text: String, query: String) -> [Range<String.Index>] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        var found: [Range<String.Index>] = []
        var start = text.startIndex
        while start < text.endIndex, let range = text.range(of: needle, options: matchOptions, range: start..<text.endIndex) {
            found.append(range)
            if range.upperBound <= start {
                break
            }
            start = range.upperBound
        }
        return found
    }

    private static let matchOptions: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive
    ]
}

public enum SearchScope: String, Equatable, Codable, CaseIterable {
    case all
    case clipboard
    case appsAndSettings
}

public struct AppEntry: Equatable, Hashable, Codable, Identifiable, Sendable {
    public var name: String
    public var path: String
    /// Other names for the same app, such as the English bundle name or a localized title.
    public var aliases: [String]
    public var id: String { path }

    public init(name: String, path: String, aliases: [String] = []) {
        self.name = name
        self.path = path
        self.aliases = aliases
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        path = try container.decode(String.self, forKey: .path)
        aliases = try container.decodeIfPresent([String].self, forKey: .aliases) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case name, path, aliases
    }
}

public struct SettingsPane: Equatable, Hashable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var keywords: [String]
    public var url: String
}

public enum SearchHit: Equatable, Identifiable {
    case app(AppEntry)
    case settings(SettingsPane)
    case clipboard(ClipboardRecord)

    public var id: String {
        switch self {
        case .app(let app):
            return "app:\(app.path)"
        case .settings(let pane):
            return "settings:\(pane.id)"
        case .clipboard(let record):
            return "clip:\(record.id.uuidString)"
        }
    }

    public var title: String {
        switch self {
        case .app(let app):
            return app.name
        case .settings(let pane):
            return pane.name
        case .clipboard(let record):
            if record.kind == .image {
                if let text = record.text, !text.isEmpty { return text }
                return "이미지"
            }
            if record.kind == .file {
                if let text = record.text, !text.isEmpty { return text }
                return FileClipboard.displayTitle(for: record.filePaths ?? [])
            }
            if record.kind.isUnknown { return "" }
            return (record.text ?? "").replacingOccurrences(of: "\n", with: " ")
        }
    }
}

public struct NumberedSearchHit: Equatable, Identifiable {
    public var number: Int
    public var hit: SearchHit
    public var id: String { hit.id }

    public init(number: Int, hit: SearchHit) {
        self.number = number
        self.hit = hit
    }
}

public enum ClipboardRowNumbers {
    public static func numbered(_ hits: [SearchHit]) -> [NumberedSearchHit] {
        var next = 1
        return hits.map { hit in
            guard case .clipboard = hit else {
                return NumberedSearchHit(number: 0, hit: hit)
            }
            let number = next
            next += 1
            return NumberedSearchHit(number: number, hit: hit)
        }
    }
}

public enum SectionKind: String, Equatable {
    case apps
    case settings
    case clipboard
}

public struct SearchSection: Equatable, Identifiable {
    public var kind: SectionKind
    public var hits: [SearchHit]
    public var id: String { kind.rawValue }
}

public struct SearchResult: Equatable {
    public var sections: [SearchSection]
    public var showsImageNote: Bool

    public var hits: [SearchHit] { sections.flatMap(\.hits) }
    public var isEmpty: Bool { hits.isEmpty }
}

public enum SearchEngine {
    public static let imageNote = "이미지는 내용으로 검색되지 않아요. 검색어를 지우면(esc) 최근 목록에서 미리보기로 찾을 수 있어요."

    public static func search(
        query: String,
        scope: SearchScope,
        clipboard: [ClipboardRecord],
        apps: [AppEntry],
        settings: [SettingsPane]
    ) -> SearchResult {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let includeClipboard = scope != .appsAndSettings
        let includeApps = scope != .clipboard
        if trimmed.isEmpty {
            return emptyQueryResult(includeClipboard: includeClipboard, clipboard: clipboard)
        }
        var sections: [SearchSection] = []
        if includeApps {
            let appHits = rankedApps(apps, query: trimmed)
            if !appHits.isEmpty {
                sections.append(SearchSection(kind: .apps, hits: appHits))
            }
            let settingHits = rankedSettings(settings, query: trimmed)
            if !settingHits.isEmpty {
                sections.append(SearchSection(kind: .settings, hits: settingHits))
            }
        }
        if includeClipboard {
            // Clipboard text stays substring-only so a short choseong or typo does not flood history.
            let clips = ClipboardListOrder.ordered(clipboard.filter { record in
                switch record.kind {
                case .text, .file:
                    return TextMatch.contains(record.text ?? "", query: trimmed)
                case .image, .unknown:
                    return false
                }
            }).map { SearchHit.clipboard($0) }
            if !clips.isEmpty {
                sections.append(SearchSection(kind: .clipboard, hits: clips))
            }
        }
        return SearchResult(sections: sections, showsImageNote: includeClipboard)
    }

    private static func emptyQueryResult(
        includeClipboard: Bool,
        clipboard: [ClipboardRecord]
    ) -> SearchResult {
        let visible = clipboard.filter { !$0.kind.isUnknown }
        guard includeClipboard, !visible.isEmpty else {
            return SearchResult(sections: [], showsImageNote: false)
        }
        let hits = ClipboardListOrder.ordered(visible).map { SearchHit.clipboard($0) }
        return SearchResult(
            sections: [SearchSection(kind: .clipboard, hits: hits)],
            showsImageNote: false
        )
    }

    private static func rankedApps(_ apps: [AppEntry], query: String) -> [SearchHit] {
        let strict = rankedAppHits(apps, query: query, allowingFuzzy: false)
        if !strict.isEmpty { return strict }
        return rankedAppHits(apps, query: query, allowingFuzzy: true)
    }

    private static func rankedAppHits(_ apps: [AppEntry], query: String, allowingFuzzy: Bool) -> [SearchHit] {
        apps.compactMap { app -> (SearchHit, MatchRank)? in
            let names = [app.name] + app.aliases
            guard let rank = NameMatch.rank(query: query, names: names, allowingFuzzy: allowingFuzzy) else {
                return nil
            }
            if !allowingFuzzy, rank == .fuzzy { return nil }
            return (.app(app), rank)
        }
        .sorted(by: rankedBefore)
        .map(\.0)
    }

    private static func rankedSettings(_ settings: [SettingsPane], query: String) -> [SearchHit] {
        let strict = settings.compactMap { pane -> (SearchHit, MatchRank)? in
            if let rank = NameMatch.rank(query: query, name: pane.name, allowingFuzzy: false) {
                return (.settings(pane), rank)
            }
            // Keywords stay substring-only. Choseong and fuzzy on keywords flooded settings results.
            if pane.keywords.contains(where: { TextMatch.contains($0, query: query) }) {
                return (.settings(pane), .substring)
            }
            return nil
        }
        .sorted(by: rankedBefore)
        .map(\.0)
        if !strict.isEmpty { return strict }
        return settings.compactMap { pane -> (SearchHit, MatchRank)? in
            guard let rank = NameMatch.rank(query: query, name: pane.name, allowingFuzzy: true),
                  rank == .fuzzy else { return nil }
            return (.settings(pane), rank)
        }
        .sorted(by: rankedBefore)
        .map(\.0)
    }

    private static func rankedBefore(
        _ lhs: (SearchHit, MatchRank),
        _ rhs: (SearchHit, MatchRank)
    ) -> Bool {
        if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
        return lhs.0.title.localizedStandardCompare(rhs.0.title) == .orderedAscending
    }
}

public enum SearchNavigation {
    public static func move(index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index + delta, 0), count - 1)
    }

    public static func cycle(_ scope: SearchScope, by delta: Int) -> SearchScope {
        let all = SearchScope.allCases
        let current = all.firstIndex(of: scope) ?? 0
        let count = all.count
        let raw = (current + delta) % count
        let wrapped = raw < 0 ? raw + count : raw
        return all[wrapped]
    }
}

public enum EscapeAction: Equatable {
    case clearQuery
    case close
}

public enum EscapeRouting {
    public static func action(for query: String) -> EscapeAction {
        query.isEmpty ? .close : .clearQuery
    }
}

public enum ClipboardCopyRouting {
    /// ⌘C copies the selected clipboard row only when the search field has no selected text.
    /// App and Settings rows leave ⌘C alone so the field can copy its own selection.
    public static func copiesSelectedItem(selectedIsClipboard: Bool, queryHasSelection: Bool) -> Bool {
        selectedIsClipboard && !queryHasSelection
    }
}
