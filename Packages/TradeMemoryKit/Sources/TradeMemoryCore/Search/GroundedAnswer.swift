import Foundation

/// An answer assembled only from sentences that technicians wrote. Nothing here is generated.
public struct GroundedAnswer: Sendable, Hashable {
    public enum Basis: String, Sendable, CaseIterable {
        case expertReviewed, fieldConfirmed, disagreement, communityOpinion
    }

    public struct Passage: Sendable, Hashable, Identifiable {
        public enum Kind: String, Sendable { case diagnosticStep, solution, failedAttempt, warning }
        public let id: Int
        public let kind: Kind
        /// Verbatim text from the cited revision.
        public let quote: String
        public let cardID: EntityID<KnowledgeCard>
        public let revisionID: EntityID<CardRevision>
        public let basis: Basis
    }

    public enum Outcome: Sendable, Hashable {
        case answered([Passage])
        /// Nothing readable matched well enough. The app must say so and stop.
        case insufficientEvidence
    }

    public let outcome: Outcome
    /// Cards that matched but have an open safety report. They are listed, never quoted.
    public let withheldCardIDs: [EntityID<KnowledgeCard>]
    public let needsQualifiedPerson: Bool

    public var citedCardIDs: [EntityID<KnowledgeCard>] {
        guard case .answered(let passages) = outcome else { return [] }
        var seen: Set<EntityID<KnowledgeCard>> = []
        return passages.map(\.cardID).filter { seen.insert($0).inserted }
    }

    /// True when every passage appears word for word in the card revision it cites.
    /// Any future generative composer must pass this check before its output is shown.
    public func isFullyGrounded(in cards: [KnowledgeCard]) -> Bool {
        guard case .answered(let passages) = outcome else { return true }
        return passages.allSatisfy { passage in
            guard let content = cards.first(where: { $0.id == passage.cardID })?.revision(passage.revisionID)?.content
            else { return false }
            return Self.quotable(content).contains { $0.text == passage.quote && $0.kind == passage.kind }
        }
    }

    static func quotable(_ content: CardContent) -> [(kind: Passage.Kind, text: String)] {
        content.warnings.map { (.warning, $0.text) } + content.diagnosticSteps.map { (.diagnosticStep, $0) }
            + content.solution.map { (.solution, $0) } + content.failedAttempts.map { (.failedAttempt, $0.tried) }
    }
}

public struct GroundedAnswerer: Sendable {
    /// At least this share of the question's meaningful words must appear in a card.
    static let minimumCoverage = 0.6
    static let maximumCards = 3

    public init() {}

    /// `documents` must already be limited to cards the viewer may read in the current scope.
    public func answer(_ question: String, from documents: [SearchDocument]) -> GroundedAnswer {
        let hits = SearchEngine(documents: documents).search(question).hits.filter { $0.coverage >= Self.minimumCoverage }
        let withheld = hits.filter { $0.evidence.standing == .safetyConcern }.map(\.id)
        let usable = hits.filter { $0.evidence.standing != .safetyConcern && $0.card.status == .published }
            .prefix(Self.maximumCards)

        var passages: [GroundedAnswer.Passage] = []
        var hazards: Set<Hazard> = []
        for hit in usable {
            let content = hit.card.content
            hazards.formUnion(SafetyClassifier.hazards(in: content))
            hazards.formUnion(content.warnings.map(\.hazard))
            for item in GroundedAnswer.quotable(content) where !item.text.isBlank {
                passages.append(GroundedAnswer.Passage(
                    id: passages.count, kind: item.kind, quote: item.text, cardID: hit.id,
                    revisionID: hit.card.current.id, basis: Self.basis(hit.evidence)))
            }
        }
        return GroundedAnswer(
            outcome: passages.isEmpty ? .insufficientEvidence : .answered(passages),
            withheldCardIDs: withheld, needsQualifiedPerson: hazards.contains(where: \.needsQualifiedPerson))
    }

    static func basis(_ evidence: EvidenceSummary) -> GroundedAnswer.Basis {
        switch evidence.standing {
        case .mixed, .notWorking, .safetyConcern: .disagreement
        case .confirmed: evidence.isExpertReviewed ? .expertReviewed : .fieldConfirmed
        case .unconfirmed, .singleConfirmation: evidence.isExpertReviewed ? .expertReviewed : .communityOpinion
        }
    }
}
