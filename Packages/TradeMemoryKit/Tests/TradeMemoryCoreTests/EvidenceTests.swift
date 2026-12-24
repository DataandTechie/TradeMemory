import Foundation
import Testing
@testable import TradeMemoryCore

@Suite struct EvidenceTests {
    @Test func countsEachTechnicianOnceUsingTheirLatestReport() {
        let card = makeCard()
        let summary = EvidenceSummary(card: card, confirmations: [
            report(card, techA, .workedExactly, after: 1), report(card, techA, .workedExactly, after: 2),
            report(card, techA, .didNotWork, after: 3),
        ])
        #expect(summary.successfulTechnicians == 0)
        #expect(summary.unsuccessfulTechnicians == 1)
        #expect(summary.standing == .notWorking)
    }

    @Test func authorsOwnReportIsNotIndependent() {
        let card = makeCard()
        let summary = EvidenceSummary(card: card, confirmations: [report(card, author, .workedExactly)])
        #expect(summary.standing == .unconfirmed)
        #expect(summary.authorReportedSuccess)
        #expect(summary.successfulTechnicians == 0)
    }

    @Test func standingFollowsIndependentResults() {
        let card = makeCard()
        func standing(_ items: [FieldConfirmation]) -> EvidenceSummary.Standing {
            EvidenceSummary(card: card, confirmations: items).standing
        }
        #expect(standing([]) == .unconfirmed)
        #expect(standing([report(card, techA, .needsMoreInformation)]) == .unconfirmed)
        #expect(standing([report(card, techA, .workedExactly)]) == .singleConfirmation)
        #expect(standing([report(card, techA, .workedExactly), report(card, techB, .workedWithModification)]) == .confirmed)
        #expect(standing([report(card, techA, .workedExactly), report(card, techB, .didNotWork)]) == .mixed)
    }

    @Test func unsafeReportOverridesEverythingUntilSomeoneElseReviewsIt() {
        let card = makeCard()
        let items = [
            report(card, techA, .workedExactly), report(card, techB, .workedExactly),
            report(card, expert, .unsafeOrInaccurate, after: 10),
        ]
        func review(_ who: EntityID<UserProfile>, after seconds: Double) -> ExpertReview {
            ExpertReview(
                cardID: card.id, revisionID: card.current.id, reviewerID: who, outcome: .clearedSafetyReport,
                createdAt: testNow.addingTimeInterval(seconds))
        }
        #expect(EvidenceSummary(card: card, confirmations: items).standing == .safetyConcern)
        #expect(EvidenceSummary(card: card, confirmations: items, reviews: [review(author, after: 20)]).standing == .safetyConcern)
        #expect(EvidenceSummary(card: card, confirmations: items, reviews: [review(expert, after: 5)]).standing == .safetyConcern)
        #expect(EvidenceSummary(card: card, confirmations: items, reviews: [review(expert, after: 20)]).openSafetyReports == 0)
    }

    @Test func editingDoesNotClearAnOpenSafetyReport() {
        var card = makeCard()
        let unsafe = report(card, techA, .unsafeOrInaccurate)
        var content = card.content
        content.solution = ["Something else"]
        card.append(content, editorID: author, changeNote: "", at: testNow.addingTimeInterval(60))
        #expect(EvidenceSummary(card: card, confirmations: [unsafe]).standing == .safetyConcern)
    }

    @Test func changingTheProcedureRetiresEarlierReportsButATypoFixDoesNot() {
        var card = makeCard()
        let items = [report(card, techA, .workedExactly), report(card, techB, .workedExactly)]
        let approval = ExpertReview(
            cardID: card.id, revisionID: card.current.id, reviewerID: expert, outcome: .approved, createdAt: testNow)
        var content = card.content
        content.title = "Dishwasher won't drain"
        card.append(content, editorID: author, changeNote: "Title", at: testNow)
        #expect(EvidenceSummary(card: card, confirmations: items, reviews: [approval]).standing == .confirmed)

        content.solution = ["Replace the pump"]
        card.append(content, editorID: author, changeNote: "New fix", at: testNow)
        let summary = EvidenceSummary(card: card, confirmations: items, reviews: [approval])
        #expect(summary.standing == .unconfirmed)
        #expect(summary.earlierVersionReports == 2)
        #expect(!summary.isExpertReviewed)
    }

    @Test func ignoresRecordsFromOtherCards() {
        #expect(EvidenceSummary(card: makeCard(), confirmations: [report(makeCard(), techA, .workedExactly)]).counts.isEmpty)
    }
}

@Suite struct ReputationTests {
    private func reputation(
        cards: [KnowledgeCard], confirmations: [FieldConfirmation] = [], comments: [CardComment] = [], profile: UserProfile? = nil
    ) -> Reputation {
        Reputation(
            userID: author, trade: .applianceRepair, profile: profile, cards: cards, confirmations: confirmations,
            reviews: [], comments: comments, reports: [])
    }

    @Test func fieldProvenCountsDistinctPeopleNotReports() {
        let cards = (0..<5).map { _ in makeCard() }
        let sameFriend = cards.map { report($0, techA, .workedExactly) }
        let badge = reputation(cards: cards, confirmations: sameFriend).badges.first { $0.kind == .fieldProven }
        #expect(badge?.count == 1)
        #expect(badge?.isEarned == false)
    }

    @Test func badgesAreHeldWhileASafetyReportIsOpen() {
        let card = makeCard()
        let good = [techA, techB, expert].map { report(card, $0, .workedExactly) }
        #expect(reputation(cards: [card], confirmations: good).earned.map(\.kind) == [.fieldProven])
        let result = reputation(cards: [card], confirmations: good + [report(card, techB, .unsafeOrInaccurate, after: 9)])
        #expect(result.isOnHold)
        #expect(result.earned.isEmpty)
    }

    @Test func selfReportedQualificationEarnsNothing() {
        let claimed = UserProfile(
            id: author, displayName: "A",
            qualifications: [Qualification(title: "X", trade: .applianceRepair, status: .selfReported)], joinedAt: testNow)
        #expect(reputation(cards: [], profile: claimed).earned.isEmpty)
    }

    @Test func correctingYourOwnCardEarnsNothing() {
        let own = makeCard(), other = makeCard(author: techA)
        func correction(_ card: KnowledgeCard) -> CardComment {
            CardComment(
                cardID: card.id, revisionID: card.current.id, authorID: author, kind: .correction, text: "x",
                createdAt: testNow, acceptedAt: testNow)
        }
        let badge = reputation(cards: [own, other], comments: [correction(own), correction(other)])
            .badges.first { $0.kind == .trustedCorrector }
        #expect(badge?.count == 1)
    }
}
