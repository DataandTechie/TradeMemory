import Foundation

public enum FeedFilter: String, Sendable, CaseIterable, Identifiable {
    case recommended, newest, mostConfirmed, expertReviewed, regional, unresolved
    public var id: Self { self }
}

public struct FeedItem: Sendable, Hashable, Identifiable {
    /// Why the card is shown. The feed always says so.
    public enum Reason: Sendable, Hashable {
        case followedBrand(String), followedExpert, recentlyConfirmed, matchesInterest(String), newInTrade
    }
    public let card: KnowledgeCard
    public let evidence: EvidenceSummary
    public let reason: Reason
    public var id: EntityID<KnowledgeCard> { card.id }
}

public struct FollowList: Codable, Sendable, Hashable {
    public var experts: Set<EntityID<UserProfile>>
    public var brands: Set<String>
    public init(experts: Set<EntityID<UserProfile>> = [], brands: Set<String> = []) {
        self.experts = experts
        self.brands = brands
    }
}

public enum FeedBuilder {
    public static func build(
        cards: [(KnowledgeCard, EvidenceSummary)], viewer: UserProfile, follows: FollowList,
        filter: FeedFilter, now: Date
    ) -> [FeedItem] {
        let items = cards
            .filter { $0.0.status == .published && $0.0.content.trade == viewer.primaryTrade }
            .map { FeedItem(card: $0.0, evidence: $0.1, reason: reason($0.0, $0.1, viewer, follows, now)) }

        func newestFirst(_ a: FeedItem, _ b: FeedItem) -> Bool {
            (a.card.updatedAt, a.id.description) > (b.card.updatedAt, b.id.description)
        }
        switch filter {
        case .newest:
            return items.sorted(by: newestFirst)
        case .recommended:
            // Cards with an open safety concern are findable by search but never recommended.
            return items.filter { $0.evidence.standing != .safetyConcern }.sorted {
                let (a, b) = (rank($0.reason), rank($1.reason))
                return a == b ? newestFirst($0, $1) : a < b
            }
        case .mostConfirmed:
            return items.filter { $0.evidence.successfulTechnicians > 0 && $0.evidence.standing != .safetyConcern }.sorted {
                let (a, b) = ($0.evidence, $1.evidence)
                if a.successfulTechnicians != b.successfulTechnicians { return a.successfulTechnicians > b.successfulTechnicians }
                if a.unsuccessfulTechnicians != b.unsuccessfulTechnicians { return a.unsuccessfulTechnicians < b.unsuccessfulTechnicians }
                return newestFirst($0, $1)
            }
        case .expertReviewed:
            return items.filter(\.evidence.isExpertReviewed).sorted(by: newestFirst)
        case .regional:
            return items.filter { item in
                item.card.content.regionalNotes.contains { note in
                    note.regionCode == viewer.countryCode || note.regionCode == viewer.subdivisionCode
                }
            }.sorted(by: newestFirst)
        case .unresolved:
            return items.filter {
                $0.card.content.solution.isEmpty || [.mixed, .notWorking, .safetyConcern].contains($0.evidence.standing)
            }.sorted(by: newestFirst)
        }
    }

    private static func rank(_ reason: FeedItem.Reason) -> Int {
        switch reason {
        case .followedBrand, .followedExpert: 0
        case .recentlyConfirmed: 1
        case .matchesInterest: 2
        case .newInTrade: 3
        }
    }

    private static func reason(
        _ card: KnowledgeCard, _ evidence: EvidenceSummary, _ viewer: UserProfile, _ follows: FollowList, _ now: Date
    ) -> FeedItem.Reason {
        if follows.experts.contains(card.authorID) { return .followedExpert }
        if follows.brands.contains(card.content.equipment.brand) { return .followedBrand(card.content.equipment.brand) }
        if let last = evidence.lastSuccessAt, now.timeIntervalSince(last) < 14 * 86_400 { return .recentlyConfirmed }
        let category = card.content.equipment.category
        if viewer.interests.contains(where: { $0.caseInsensitiveCompare(category) == .orderedSame }) {
            return .matchesInterest(category)
        }
        return .newInTrade
    }
}
