import Foundation

enum TextNormalizer {
    private static let stopWords: Set<String> = [
        "a", "an", "and", "are", "at", "but", "do", "does", "doesn", "for", "from", "has", "have", "how", "i", "in", "is",
        "it", "its", "my", "no", "not", "of", "on", "or", "the", "this", "that", "to", "t", "s", "was", "what", "when",
        "why", "will", "with", "won", "can", "after", "before", "if", "be", "by", "up", "out",
    ]

    /// Lowercased, accent-free words with a light plural and "-ing" reduction.
    static func terms(_ text: String) -> [String] {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        return folded.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !stopWords.contains($0) }.map(stem)
    }

    /// Query words, plus adjacent pieces of a split code such as "E 21" or "WX-200" joined together.
    static func queryTerms(_ text: String) -> [String] {
        let joinedCodes = text.split(whereSeparator: \.isWhitespace)
            .filter { $0.contains(where: \.isNumber) && $0.contains(where: \.isLetter) }
            .map { code(String($0)) }
        // A hyphenated code is one term; its fragments would dilute coverage.
        let rest = text.split(whereSeparator: \.isWhitespace)
            .filter { !($0.contains(where: \.isNumber) && $0.contains(where: \.isLetter)) }
            .flatMap { terms(String($0)) }
        var merged: [String] = []
        for term in rest {
            if term.allSatisfy(\.isNumber), let last = merged.last, last.count <= 2, last.allSatisfy(\.isLetter) {
                merged[merged.count - 1] = last + term
            } else {
                merged.append(term)
            }
        }
        var seen: Set<String> = []
        return (joinedCodes + merged).filter { seen.insert($0).inserted }
    }

    static func code(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func stem(_ word: String) -> String {
        guard !word.contains(where: \.isNumber) else { return word }
        if word.count > 5, word.hasSuffix("ing") {
            var base = String(word.dropLast(3))
            if let last = base.last, base.dropLast().last == last, !"ls".contains(last) { base.removeLast() }
            return base
        }
        if word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }
}

enum Synonyms {
    private static let groups: [[String]] = [
        ["refrigerator", "fridge", "refrigeration"],
        ["washer", "laundry"],
        ["stove", "range", "cooktop"],
        ["igniter", "ignitor", "glowbar"],
        ["drain", "pump", "draining"],
        ["leak", "drip", "water"],
        ["noise", "noisy", "loud", "grinding", "squealing", "rumble"],
        ["heat", "hot", "warm", "heater"],
        ["frost", "ice", "defrost"],
        ["fuse", "cutoff"],
        ["clog", "clogged", "blocked", "restricted", "obstruction"],
        ["gasket", "seal"],
        ["thermistor", "sensor", "ntc"],
        ["meter", "multimeter", "ohmmeter"],
    ]

    private static let lookup: [String: Set<String>] = {
        var result: [String: Set<String>] = [:]
        for group in groups {
            let terms = Set(group.flatMap(TextNormalizer.terms))
            for term in terms { result[term, default: []].formUnion(terms.subtracting([term])) }
        }
        return result
    }()

    static let allTerms: Set<String> = Set(lookup.keys)
    static func of(_ term: String) -> [String] { (lookup[term] ?? []).sorted() }
}

enum EditDistance {
    /// Optimal string alignment distance: a swap of neighbouring letters costs one.
    static func between(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var twoAgo = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + [Int](repeating: 0, count: b.count)
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    current[j] = min(current[j], twoAgo[j - 2] + 1)
                }
            }
            (twoAgo, previous) = (previous, current)
        }
        return previous[b.count]
    }
}
