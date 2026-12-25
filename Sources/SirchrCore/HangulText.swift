import Foundation

/// Hangul jamo composition, choseong extraction, and mixed choseong matching.
public enum HangulText {
    private static let syllableBase: UInt32 = 0xAC00
    private static let syllableEnd: UInt32 = 0xD7A3
    private static let jungCount = 21
    private static let jongCount = 28

    /// Compatibility choseong ㄱ...ㅎ (U+3131...).
    private static let choseongCompat: [Character] = [
        "ㄱ", "ㄲ", "ㄴ", "ㄷ", "ㄸ", "ㄹ", "ㅁ", "ㅂ", "ㅃ", "ㅅ",
        "ㅆ", "ㅇ", "ㅈ", "ㅉ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"
    ]

    private static let jungseongCompat: [Character] = [
        "ㅏ", "ㅐ", "ㅑ", "ㅒ", "ㅓ", "ㅔ", "ㅕ", "ㅖ", "ㅗ", "ㅘ",
        "ㅙ", "ㅚ", "ㅛ", "ㅜ", "ㅝ", "ㅞ", "ㅟ", "ㅠ", "ㅡ", "ㅢ", "ㅣ"
    ]

    /// Jongseong index 1...27. Index 0 means no final consonant.
    private static let jongseongCompat: [Character?] = [
        nil, "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ",
        "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ", "ㅁ", "ㅂ", "ㅄ", "ㅅ",
        "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"
    ]

    private static let choseongIndex: [Character: Int] = {
        var map: [Character: Int] = [:]
        for (index, character) in choseongCompat.enumerated() {
            map[character] = index
        }
        for index in 0..<19 {
            if let scalar = UnicodeScalar(0x1100 + index) {
                map[Character(scalar)] = index
            }
        }
        return map
    }()

    private static let jungseongIndex: [Character: Int] = {
        var map: [Character: Int] = [:]
        for (index, character) in jungseongCompat.enumerated() {
            map[character] = index
        }
        for index in 0..<21 {
            if let scalar = UnicodeScalar(0x1161 + index) {
                map[Character(scalar)] = index
            }
        }
        return map
    }()

    private static let jongseongIndex: [Character: Int] = {
        var map: [Character: Int] = [:]
        for (index, character) in jongseongCompat.enumerated() {
            if let character {
                map[character] = index
            }
        }
        for index in 1..<28 {
            if let scalar = UnicodeScalar(0x11A7 + index) {
                map[Character(scalar)] = index
            }
        }
        return map
    }()

    /// Compound jongseong split when a vowel follows: 닭 + ㅏ → 달가.
    private static let splitJong: [Int: (Int, Int)] = [
        3: (1, 9), 5: (4, 12), 6: (4, 18), 9: (8, 1), 10: (8, 6),
        11: (8, 7), 12: (8, 9), 13: (8, 16), 14: (8, 17), 15: (8, 18),
        20: (17, 9)
    ]

    /// Jongseong index → choseong index when that consonant starts the next syllable.
    private static let jongToCho: [Int: Int] = [
        1: 0, 2: 1, 4: 2, 7: 3, 8: 5, 16: 6, 17: 7, 19: 9,
        20: 10, 21: 11, 22: 12, 23: 14, 24: 15, 25: 16, 26: 17, 27: 18
    ]

    public static func compose(_ text: String) -> String {
        compose(text, attachFinalJongBeforeHangul: true)
    }

    /// Search composition keeps a trailing choseong when the next character is Hangul,
    /// so mixed queries such as "카ㅋ오" stay mixed instead of becoming "카코".
    public static func composeForSearch(_ text: String) -> String {
        compose(text, attachFinalJongBeforeHangul: false)
    }

    private static func compose(_ text: String, attachFinalJongBeforeHangul: Bool) -> String {
        let chars = Array(text)
        var output = ""
        var cho: Int?
        var jung: Int?
        var jong: Int?

        func flush() {
            if let cho, let jung {
                output.append(syllable(cho: cho, jung: jung, jong: jong ?? 0))
            } else if let cho {
                output.append(choseongCompat[cho])
            } else if let jung {
                output.append(jungseongCompat[jung])
            }
            cho = nil
            jung = nil
            jong = nil
        }

        for (offset, raw) in chars.enumerated() {
            if let scalar = singleScalar(raw), scalar >= syllableBase, scalar <= syllableEnd {
                flush()
                let parts = decompose(scalar)
                cho = parts.cho
                jung = parts.jung
                jong = parts.jong == 0 ? nil : parts.jong
                continue
            }
            // ㄱ is both a leading and trailing consonant. Prefer jongseong on an open syllable.
            if cho != nil, jung != nil, jong == nil, let jongIndex = jongseongIndex[raw] {
                let next = offset + 1 < chars.count ? chars[offset + 1] : nil
                let nextIsVowel = next.flatMap { jungseongIndex[$0] } != nil
                let nextIsHangul = next.map(isHangulLetter) ?? false
                if nextIsVowel {
                    // Leave jong empty so the vowel handler peels this consonant into the next syllable.
                } else if attachFinalJongBeforeHangul || !nextIsHangul {
                    jong = jongIndex
                    continue
                } else if let choIndex = choseongIndex[raw] {
                    flush()
                    cho = choIndex
                    continue
                }
            }
            if let choIndex = choseongIndex[raw] {
                if cho == nil, jung == nil {
                    cho = choIndex
                } else {
                    flush()
                    cho = choIndex
                }
                continue
            }
            if let jungIndex = jungseongIndex[raw] {
                if let jongIndex = jong, let choIndex = cho, let jungIndexExisting = jung {
                    if let split = splitJong[jongIndex] {
                        output.append(syllable(cho: choIndex, jung: jungIndexExisting, jong: split.0))
                        cho = split.1
                        jung = jungIndex
                        jong = nil
                    } else if let nextCho = jongToCho[jongIndex] {
                        output.append(syllable(cho: choIndex, jung: jungIndexExisting, jong: 0))
                        cho = nextCho
                        jung = jungIndex
                        jong = nil
                    } else {
                        flush()
                        jung = jungIndex
                    }
                } else if cho != nil, jung == nil {
                    jung = jungIndex
                } else {
                    flush()
                    jung = jungIndex
                }
                continue
            }
            if jongseongIndex[raw] != nil {
                flush()
                output.append(normalizeJamo(raw))
                continue
            }
            flush()
            output.append(raw)
        }
        flush()
        return output
    }

    public static func isChoseongJamo(_ character: Character) -> Bool {
        choseongIndex[character] != nil && syllableParts(character) == nil
    }

    public static func containsChoseongJamo(_ text: String) -> Bool {
        composeForSearch(text).contains { isChoseongJamo($0) }
    }

    public static func choseong(of character: Character) -> Character? {
        if let index = choseongIndex[character] {
            return choseongCompat[index]
        }
        guard let parts = syllableParts(character) else { return nil }
        return choseongCompat[parts.cho]
    }

    /// Choseong letters of Hangul syllables. Non-Hangul characters are kept. Spaces are dropped.
    public static func choseongString(_ text: String) -> String {
        var result = ""
        for character in compose(text) where !character.isWhitespace {
            if let cho = choseong(of: character) {
                result.append(cho)
            } else {
                result.append(character)
            }
        }
        return result
    }

    /// Mixed query such as "카ㅋ오" or choseong "ㅋㅋㅌ" against a display name.
    public static func matches(_ name: String, query: String) -> Bool {
        let forms = [query, composeForSearch(query)]
        for form in forms where form.contains(where: isChoseongJamo) {
            let letters = form.filter { !$0.isWhitespace }
            // A single choseong matches too many names to be useful.
            if letters.count < 2 { continue }
            if matchesComposed(name, query: form) { return true }
        }
        return false
    }

    private static func matchesComposed(_ name: String, query: String) -> Bool {
        let needle = Array(query.filter { !$0.isWhitespace })
        let haystack = Array(compose(name).filter { !$0.isWhitespace })
        guard !needle.isEmpty, !haystack.isEmpty else { return false }
        if contiguousMatch(haystack: haystack, needle: needle) {
            return true
        }
        if needle.count >= 2, needle.allSatisfy(isChoseongJamo) {
            return isSubsequence(needle, of: haystack.compactMap(choseong(of:)))
        }
        return false
    }

    private static func contiguousMatch(haystack: [Character], needle: [Character]) -> Bool {
        guard needle.count <= haystack.count else { return false }
        let lastStart = haystack.count - needle.count
        for start in 0...lastStart {
            var matched = true
            for offset in 0..<needle.count where !characterMatches(query: needle[offset], name: haystack[start + offset]) {
                matched = false
                break
            }
            if matched { return true }
        }
        return false
    }

    private static func characterMatches(query: Character, name: Character) -> Bool {
        if equalIgnoringCase(query, name) { return true }
        guard isChoseongJamo(query), let nameCho = choseong(of: name), let queryCho = choseong(of: query) else {
            return false
        }
        return nameCho == queryCho
    }

    private static func isSubsequence(_ needle: [Character], of haystack: [Character]) -> Bool {
        var index = 0
        for character in haystack where index < needle.count {
            if character == needle[index] {
                index += 1
            }
        }
        return index == needle.count
    }

    private static func syllable(cho: Int, jung: Int, jong: Int) -> Character {
        let value = syllableBase + UInt32((cho * jungCount + jung) * jongCount + jong)
        return Character(UnicodeScalar(value)!)
    }

    private struct SyllableParts {
        var cho: Int
        var jung: Int
        var jong: Int
    }

    private static func decompose(_ value: UInt32) -> SyllableParts {
        let offset = Int(value - syllableBase)
        let cho = offset / (jungCount * jongCount)
        let jung = (offset % (jungCount * jongCount)) / jongCount
        let jong = offset % jongCount
        return SyllableParts(cho: cho, jung: jung, jong: jong)
    }

    private static func isHangulLetter(_ character: Character) -> Bool {
        if syllableParts(character) != nil { return true }
        if choseongIndex[character] != nil { return true }
        if jungseongIndex[character] != nil { return true }
        if jongseongIndex[character] != nil { return true }
        return false
    }

    private static func syllableParts(_ character: Character) -> SyllableParts? {
        guard let scalar = singleScalar(character), scalar >= syllableBase, scalar <= syllableEnd else {
            return nil
        }
        return decompose(scalar)
    }

    private static func singleScalar(_ character: Character) -> UInt32? {
        guard character.unicodeScalars.count == 1 else { return nil }
        return character.unicodeScalars.first?.value
    }

    private static func normalizeJamo(_ character: Character) -> Character {
        if let index = choseongIndex[character] {
            return choseongCompat[index]
        }
        if let index = jungseongIndex[character] {
            return jungseongCompat[index]
        }
        if let index = jongseongIndex[character], let compat = jongseongCompat[index] {
            return compat
        }
        return character
    }

    private static func equalIgnoringCase(_ lhs: Character, _ rhs: Character) -> Bool {
        String(lhs).compare(String(rhs), options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
