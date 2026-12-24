import Foundation

/// A badge always carries the counted reason it was earned, so the app can explain it.
public struct Badge: Sendable, Hashable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case verifiedQualification, fieldProven, failureTeacher, trustedCorrector, steadyContributor
    }
    public let kind: Kind
    public let trade: Trade
    public let count: Int
    public let required: Int
    public var id: Kind { kind }
    public var isEarned: Bool { count >= required }
}

public struct Reputation: Sendable, Hashable {
    public let trade: Trade
    /// All badges with progress, earned or not. Popularity is not an input anywhere.
    public let badges: [Badge]
    /// Badges are hidden while a safety report on this person's work is waiting for review.
    public let isOnHold: Bool

    public var earned: [Badge] { isOnHold ? [] : badges.filter(\.isEarned) }

    public init(
        userID: EntityID<UserProfile>, trade: Trade, profile: UserProfile?, cards: [KnowledgeCard],
        confirmations: [FieldConfirmation], reviews: [ExpertReview], comments: [CardComment], reports: [ContentReport],
        calendar: Calendar = .gregorianUTC
    ) {
        self.trade = trade
        let own = cards.filter { $0.authorID == userID && $0.status == .published && $0.content.trade == trade }
        let ownIDs = Set(own.map(\.id))
        let tradeCardIDs = Set(cards.filter { $0.content.trade == trade }.map(\.id))

        let evidence = own.map {
            EvidenceSummary(card: $0, confirmations: confirmations, reviews: reviews, comments: comments, reports: reports)
        }
        // Distinct people, so one colleague confirming ten cards counts once.
        let confirmers = Set(confirmations.filter {
            ownIDs.contains($0.cardID) && $0.technicianID != userID && $0.outcome.isSuccess
        }.map(\.technicianID))
        let failuresTaught = zip(own, evidence)
            .filter { $0.1.successfulTechnicians > 0 }
            .reduce(0) { $0 + $1.0.content.failedAttempts.count }
        let acceptedCorrections = comments.filter { comment in
            comment.authorID == userID && comment.kind == .correction && comment.acceptedAt != nil
                && tradeCardIDs.contains(comment.cardID) && !ownIDs.contains(comment.cardID)
        }.count
        let activeDates = own.map(\.createdAt)
            + confirmations.filter { $0.technicianID == userID && tradeCardIDs.contains($0.cardID) }.map(\.createdAt)
        let activeMonths = Set(activeDates.map { calendar.dateComponents([.year, .month], from: $0) }).count
        let verified = profile?.qualifications.filter { $0.status == .verified && $0.trade == trade }.count ?? 0

        badges = [
            Badge(kind: .verifiedQualification, trade: trade, count: verified, required: 1),
            Badge(kind: .fieldProven, trade: trade, count: confirmers.count, required: 3),
            Badge(kind: .failureTeacher, trade: trade, count: failuresTaught, required: 3),
            Badge(kind: .trustedCorrector, trade: trade, count: acceptedCorrections, required: 2),
            Badge(kind: .steadyContributor, trade: trade, count: activeMonths, required: 3),
        ]
        isOnHold = evidence.contains { $0.openSafetyReports > 0 }
    }
}

extension Calendar {
    public static let gregorianUTC: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()
}
