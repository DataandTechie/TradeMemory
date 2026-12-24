import Foundation

/// Countable facts about a card. There is deliberately no score or percentage.
public struct EvidenceSummary: Sendable, Hashable {
    public enum Standing: String, Sendable, CaseIterable {
        /// An unsafe report is waiting for an expert. Overrides everything else.
        case safetyConcern
        /// No independent technician has reported a result on this version.
        case unconfirmed
        /// One independent success and no failures.
        case singleConfirmation
        /// Two or more independent successes and no failures.
        case confirmed
        /// Independent technicians disagree.
        case mixed
        /// Independent technicians reported failures only.
        case notWorking
    }

    public struct Count: Sendable, Hashable {
        public let outcome: FieldOutcome
        public let technicians: Int
    }

    public let standing: Standing
    /// Results for the current procedure from independent technicians, one per technician.
    public let counts: [Count]
    public let successfulTechnicians: Int
    public let unsuccessfulTechnicians: Int
    public let lastSuccessAt: Date?
    public let modelsTested: [String]
    public let earlierVersionReports: Int
    public let authorReportedSuccess: Bool
    public let openSafetyReports: Int
    public let correctionCount: Int
    public let isExpertReviewed: Bool
    public let expertReviewedAt: Date?

    /// - Note: every collection may contain records for other cards; they are ignored.
    public init(
        card: KnowledgeCard, confirmations: [FieldConfirmation], reviews: [ExpertReview] = [],
        comments: [CardComment] = [], reports: [ContentReport] = []
    ) {
        let currentVersions = card.revisionsWithCurrentProcedure
        let onCard = confirmations.filter { $0.cardID == card.id }

        var latest: [EntityID<UserProfile>: FieldConfirmation] = [:]
        for item in onCard where currentVersions.contains(item.revisionID) && item.technicianID != card.authorID {
            if let existing = latest[item.technicianID], existing.createdAt >= item.createdAt { continue }
            latest[item.technicianID] = item
        }
        let independent = Array(latest.values)
        let successes = independent.filter(\.outcome.isSuccess)
        let failures = independent.filter { $0.outcome == .didNotWork || $0.outcome == .unsafeOrInaccurate }

        // A review by the author of their own card carries no weight.
        let validReviews = reviews.filter { $0.cardID == card.id && $0.reviewerID != card.authorID }
        let clearedAt = validReviews
            .filter { $0.outcome == .approved || $0.outcome == .clearedSafetyReport }
            .map(\.createdAt).max() ?? .distantPast
        let unsafeDates = onCard.filter { $0.outcome == .unsafeOrInaccurate }.map(\.createdAt)
            + reports.filter { $0.cardID == card.id && $0.reason == .unsafeInstructions }.map(\.createdAt)
        let openSafety = unsafeDates.filter { $0 > clearedAt }.count

        let latestReview = validReviews
            .filter { currentVersions.contains($0.revisionID) && $0.outcome != .clearedSafetyReport }
            .max { $0.createdAt < $1.createdAt }

        counts = FieldOutcome.allCases.compactMap { outcome in
            let number = independent.filter { $0.outcome == outcome }.count
            return number == 0 ? nil : Count(outcome: outcome, technicians: number)
        }
        successfulTechnicians = successes.count
        unsuccessfulTechnicians = failures.count
        lastSuccessAt = successes.map(\.createdAt).max()
        modelsTested = Set(successes.map(\.modelTested).filter { !$0.isEmpty }).sorted()
        earlierVersionReports = onCard.filter { !currentVersions.contains($0.revisionID) && $0.technicianID != card.authorID }.count
        authorReportedSuccess = onCard.contains { $0.technicianID == card.authorID && $0.outcome.isSuccess }
        openSafetyReports = openSafety
        correctionCount = comments.filter { $0.cardID == card.id && $0.kind == .correction }.count
        isExpertReviewed = latestReview?.outcome == .approved
        expertReviewedAt = latestReview?.outcome == .approved ? latestReview?.createdAt : nil

        standing = if openSafety > 0 {
            .safetyConcern
        } else if successes.isEmpty && failures.isEmpty {
            .unconfirmed
        } else if successes.isEmpty {
            .notWorking
        } else if !failures.isEmpty {
            .mixed
        } else {
            successes.count == 1 ? .singleConfirmation : .confirmed
        }
    }
}
