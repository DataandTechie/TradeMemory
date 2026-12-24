import Foundation

public struct SearchFilters: Sendable, Hashable {
    public var brand: String?
    public var standing: EvidenceSummary.Standing?
    public var regionCode: String?
    public var expertReviewedOnly = false
    public init(
        brand: String? = nil, standing: EvidenceSummary.Standing? = nil, regionCode: String? = nil,
        expertReviewedOnly: Bool = false
    ) {
        self.brand = brand
        self.standing = standing
        self.regionCode = regionCode
        self.expertReviewedOnly = expertReviewedOnly
    }
}

public enum SearchField: String, Sendable, Hashable, CaseIterable {
    case errorCode, model, brand, title, symptom, part, tool, procedure, failedAttempt, author, category, tag, trade

    var weight: Double {
        switch self {
        case .errorCode: 10
        case .model: 9
        case .brand, .title: 5
        case .symptom, .part: 4
        case .category, .tag: 3
        case .tool, .procedure, .failedAttempt, .author: 2
        case .trade: 1
        }
    }
}

public struct SearchDocument: Sendable {
    public let card: KnowledgeCard
    public let evidence: EvidenceSummary
    public let authorName: String
    public init(card: KnowledgeCard, evidence: EvidenceSummary, authorName: String) {
        self.card = card
        self.evidence = evidence
        self.authorName = authorName
    }
}

public struct SearchHit: Sendable, Hashable, Identifiable {
    public let card: KnowledgeCard
    public let evidence: EvidenceSummary
    public let matchedFields: [SearchField]
    /// Share of the query's meaningful words found in this card.
    public let coverage: Double
    let score: Double
    public var id: EntityID<KnowledgeCard> { card.id }
}

public struct SearchResults: Sendable, Hashable {
    public static let empty = SearchResults(hits: [], corrections: [:])
    public let hits: [SearchHit]
    /// Spelling fixes that were applied, shown to the user so they can object.
    public let corrections: [String: String]
}

/// Offline search over cards the caller may read. Callers must pass cards through `ViewerContext` first.
public struct SearchEngine: Sendable {
    private struct Entry: Sendable {
        let document: SearchDocument
        let terms: [String: Set<SearchField>]
    }

    private let entries: [Entry]
    private let documentFrequency: [String: Int]

    public init(documents: [SearchDocument]) {
        entries = documents.map { Entry(document: $0, terms: Self.terms(for: $0)) }
        var frequency: [String: Int] = [:]
        for entry in entries { for term in entry.terms.keys { frequency[term, default: 0] += 1 } }
        documentFrequency = frequency
    }

    public func search(_ query: String, filters: SearchFilters = SearchFilters(), limit: Int = 50) -> SearchResults {
        let candidates = entries.filter { Self.passes($0.document, filters) }
        let words = TextNormalizer.queryTerms(query)
        guard !words.isEmpty else {
            let hits = query.isBlank && filters == SearchFilters() ? [] : candidates.map {
                SearchHit(card: $0.document.card, evidence: $0.document.evidence, matchedFields: [], coverage: 0, score: 0)
            }
            return SearchResults(hits: Array(hits.sorted(by: Self.order).prefix(limit)), corrections: [:])
        }

        var corrections: [String: String] = [:]
        let alternatives: [[(term: String, factor: Double)]] = words.map { word in
            let expansion = expand(word)
            if let corrected = expansion.correction { corrections[word] = corrected }
            return expansion.terms
        }

        let hits: [SearchHit] = candidates.compactMap { entry in
            var score = 0.0
            var matched = 0
            var fields: Set<SearchField> = []
            for options in alternatives {
                var best = 0.0
                for option in options {
                    guard let found = entry.terms[option.term] else { continue }
                    fields.formUnion(found)
                    let weight = found.map(\.weight).max() ?? 0
                    best = max(best, weight * option.factor * rarity(option.term))
                }
                if best > 0 { matched += 1 }
                score += best
            }
            guard matched > 0 else { return nil }
            let coverage = Double(matched) / Double(words.count)
            return SearchHit(
                card: entry.document.card, evidence: entry.document.evidence,
                matchedFields: SearchField.allCases.filter(fields.contains), coverage: coverage,
                score: score * coverage * coverage)
        }
        return SearchResults(hits: Array(hits.sorted(by: Self.order).prefix(limit)), corrections: corrections)
    }

    /// Relevance first. Evidence only breaks ties, so a popular card cannot outrank the right one.
    private static func order(_ a: SearchHit, _ b: SearchHit) -> Bool {
        if abs(a.score - b.score) > 0.000_1 { return a.score > b.score }
        if a.evidence.successfulTechnicians != b.evidence.successfulTechnicians {
            return a.evidence.successfulTechnicians > b.evidence.successfulTechnicians
        }
        return a.id.description < b.id.description
    }

    private func rarity(_ term: String) -> Double {
        log(1 + Double(entries.count) / Double(documentFrequency[term] ?? 1))
    }

    private func expand(_ word: String) -> (terms: [(term: String, factor: Double)], correction: String?) {
        var options: [(term: String, factor: Double)] = [(word, 1)]
        for synonym in Synonyms.of(word) { options.append((synonym, 0.8)) }
        for term in documentFrequency.keys where word.count >= 3 && term.count > word.count && term.hasPrefix(word) {
            options.append((term, 0.7))
        }
        let isKnown = options.contains { documentFrequency[$0.term] != nil }
        // Codes and model numbers are never guessed: E21 and E24 are different faults.
        guard !isKnown, word.count >= 4, !word.contains(where: \.isNumber) else { return (options, nil) }

        let allowed = word.count >= 8 ? 2 : 1
        let vocabulary = Set(documentFrequency.keys).union(Synonyms.allTerms)
        let nearest = vocabulary
            .filter { !$0.contains(where: \.isNumber) && abs($0.count - word.count) <= allowed }
            .map { (term: $0, distance: EditDistance.between(word, $0)) }
            .filter { $0.distance <= allowed }
            .min { ($0.distance, $0.term) < ($1.distance, $1.term) }
        guard let nearest else { return (options, nil) }
        options.append((nearest.term, 0.6))
        for synonym in Synonyms.of(nearest.term) { options.append((synonym, 0.5)) }
        return (options, nearest.term)
    }

    private static func passes(_ document: SearchDocument, _ filters: SearchFilters) -> Bool {
        let content = document.card.content
        if let brand = filters.brand, content.equipment.brand != brand { return false }
        if let standing = filters.standing, document.evidence.standing != standing { return false }
        if let region = filters.regionCode, !content.regionalNotes.contains(where: { $0.regionCode == region }) { return false }
        return !filters.expertReviewedOnly || document.evidence.isExpertReviewed
    }

    private static func terms(for document: SearchDocument) -> [String: Set<SearchField>] {
        let content = document.card.content
        var result: [String: Set<SearchField>] = [:]
        func add(_ texts: [String], _ field: SearchField) {
            for text in texts { for term in TextNormalizer.terms(text) { result[term, default: []].insert(field) } }
        }
        func addCode(_ text: String, _ field: SearchField) {
            add([text], field)
            let joined = TextNormalizer.code(text)
            if !joined.isEmpty { result[joined, default: []].insert(field) }
        }
        addCode(content.errorCode, .errorCode)
        addCode(content.equipment.model, .model)
        document.evidence.modelsTested.forEach { addCode($0, .model) }
        add([content.equipment.brand], .brand)
        add([content.equipment.category], .category)
        add([content.title], .title)
        add([content.problem] + content.symptoms, .symptom)
        add(content.parts.map(\.name), .part)
        content.parts.compactMap(\.partNumber).forEach { addCode($0, .part) }
        add(content.tools, .tool)
        add(content.diagnosticSteps + content.solution, .procedure)
        add(content.failedAttempts.flatMap { [$0.tried, $0.misleadingSymptom, $0.whatWorked] }, .failedAttempt)
        add([document.authorName], .author)
        add(content.tags, .tag)
        add([content.trade.rawValue], .trade)
        return result
    }
}
