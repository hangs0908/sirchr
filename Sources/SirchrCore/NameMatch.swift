import Foundation

/// Ranked name matching for apps and settings. Lower rank is a better match.
public enum MatchRank: Int, Comparable, Sendable {
    case exact = 0
    case prefix = 1
    case substring = 2
    case choseong = 3
    case fuzzy = 4

    public static func < (lhs: MatchRank, rhs: MatchRank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum NameMatch {
    public static func rank(query: String, names: [String]) -> MatchRank? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var best: MatchRank?
        for name in names {
            guard let rank = rank(query: trimmed, name: name) else { continue }
            if best == nil || rank < best! {
                best = rank
            }
            if best == .exact { return .exact }
        }
        return best
    }

    public static func rank(query: String, name: String) -> MatchRank? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidates = queryCandidates(trimmed)
        var best: MatchRank?
        for needle in candidates {
            guard let rank = rankComposed(query: needle, name: name) else { continue }
            if best == nil || rank < best! {
                best = rank
            }
            if best == .exact { return .exact }
        }
        return best
    }

    private static func queryCandidates(_ query: String) -> [String] {
        var candidates: [String] = []
        for value in [query, HangulText.composeForSearch(query), HangulText.compose(query)]
        where !candidates.contains(value) {
            candidates.append(value)
        }
        return candidates
    }

    private static func rankComposed(query needle: String, name: String) -> MatchRank? {
        let foldedName = fold(name)
        let foldedQuery = fold(needle)
        if foldedName == foldedQuery { return .exact }
        if foldedName.hasPrefix(foldedQuery) { return .prefix }
        if foldedName.contains(foldedQuery) { return .substring }
        if needle.contains(where: { HangulText.isChoseongJamo($0) || HangulText.choseong(of: $0) != nil }),
           HangulText.matches(name, query: needle) {
            return .choseong
        }
        if FuzzyMatch.matches(name: name, query: needle) { return .fuzzy }
        return nil
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}

enum FuzzyMatch {
    static func matches(name: String, query: String) -> Bool {
        let foldedQuery = NameMatch.fold(HangulText.composeForSearch(query))
        let queryLength = foldedQuery.count
        guard let maxDistance = maxDistance(for: queryLength) else { return false }
        let foldedName = NameMatch.fold(name)
        if foldedName.isEmpty { return false }
        if abs(foldedName.count - queryLength) <= maxDistance,
           damerauLevenshtein(foldedName, foldedQuery, limit: maxDistance) <= maxDistance {
            return true
        }
        if prefixOrWindowMatch(foldedName, query: foldedQuery, maxDistance: maxDistance) {
            return true
        }
        for word in foldedName.split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "_" }) {
            let token = String(word)
            if abs(token.count - queryLength) <= maxDistance,
               damerauLevenshtein(token, foldedQuery, limit: maxDistance) <= maxDistance {
                return true
            }
        }
        return false
    }

    /// Short queries stay exact. One edit for typical app names, two for long queries.
    static func maxDistance(for queryLength: Int) -> Int? {
        if queryLength < 3 { return nil }
        if queryLength < 8 { return 1 }
        return 2
    }

    private static func prefixOrWindowMatch(_ name: String, query: String, maxDistance: Int) -> Bool {
        let characters = Array(name)
        let queryLength = query.count
        let minLength = max(1, queryLength - maxDistance)
        let maxLength = min(characters.count, queryLength + maxDistance)
        guard minLength <= maxLength else { return false }
        for length in minLength...maxLength {
            let prefix = String(characters.prefix(length))
            if damerauLevenshtein(prefix, query, limit: maxDistance) <= maxDistance {
                return true
            }
        }
        // App names are short. Sliding windows on long strings add cost without helping launch.
        if characters.count <= 40, characters.count > queryLength + maxDistance {
            let window = queryLength
            let last = characters.count - window
            if last > 0 {
                for start in 1...last {
                    let slice = String(characters[start..<(start + window)])
                    if damerauLevenshtein(slice, query, limit: maxDistance) <= maxDistance {
                        return true
                    }
                }
            }
        }
        return false
    }

    /// Optimal string alignment distance, capped at `limit` for early exit.
    static func damerauLevenshtein(_ lhs: String, _ rhs: String, limit: Int) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        let n = a.count
        let m = b.count
        if abs(n - m) > limit { return limit + 1 }
        if n == 0 { return m }
        if m == 0 { return n }
        var previous = Array(0...m)
        var current = Array(repeating: 0, count: m + 1)
        var beforePrevious = Array(repeating: 0, count: m + 1)
        for i in 1...n {
            current[0] = i
            var rowMin = current[0]
            for j in 1...m {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + cost
                )
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    value = min(value, beforePrevious[j - 2] + 1)
                }
                current[j] = value
                rowMin = min(rowMin, value)
            }
            if rowMin > limit { return limit + 1 }
            beforePrevious = previous
            previous = current
            current = Array(repeating: 0, count: m + 1)
        }
        return previous[m]
    }
}
