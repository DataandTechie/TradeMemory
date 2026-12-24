import Foundation
import Testing
@testable import TradeMemoryCore

@Suite struct SearchTests {
    static let snapshot = SampleData.snapshot(now: testNow)

    static var publicDocuments: [SearchDocument] {
        let viewer = ViewerContext(
            userID: SampleData.currentUserID, spaces: snapshot.spaces, memberships: snapshot.memberships)
        return viewer.readable(snapshot.cards, in: .publicOnly).map { card in
            SearchDocument(
                card: card,
                evidence: EvidenceSummary(
                    card: card, confirmations: snapshot.confirmations, reviews: snapshot.reviews, comments: snapshot.comments),
                authorName: snapshot.profiles.first { $0.id == card.authorID }?.displayName ?? "")
        }
    }
    let engine = SearchEngine(documents: publicDocuments)

    private func top(_ query: String) -> String? { engine.search(query).hits.first?.card.content.title }

    @Test(arguments: [
        ("E21", "Dishwasher stops with water"), ("E 21", "Dishwasher stops with water"), ("f09", "Front-load washer"),
        ("sdw4200", "Dishwasher stops with water"), ("SWF-900", "Front-load washer"),
        ("fridge warm but freezer cold", "Refrigerator section warm"), ("my dryer won't heat", "Electric dryer"),
        ("dishwaser standing water", "Dishwasher stops with water"), ("clamp meter", "Gas oven"),
        ("ignitor glows", "Gas oven"), ("ice maker not filling", "Ice maker"),
    ])
    func findsTheRightCardFirst(query: String, expected: String) {
        #expect(top(query)?.hasPrefix(expected) == true, "\(query) gave \(top(query) ?? "nothing")")
    }

    @Test func reportsSpellingCorrections() { #expect(engine.search("dishwaser").corrections == ["dishwaser": "dishwasher"]) }

    @Test func neverGuessesCodesOrModels() {
        #expect(engine.search("E24").hits.isEmpty)
        #expect(engine.search("SWF-901").hits.isEmpty)
    }

    @Test func searchesByAuthorAndPart() {
        #expect(engine.search("Tomasz").hits.map(\.card.content.title) == ["Ice maker stops filling"])
        #expect(engine.search("thermal fuse").hits.count == 2)
    }

    @Test func filtersNarrowResults() {
        #expect(engine.search("", filters: SearchFilters(standing: .safetyConcern)).hits.count == 1)
        #expect(engine.search("", filters: SearchFilters(regionCode: "US")).hits.count == 1)
        #expect(engine.search("dryer", filters: SearchFilters(expertReviewedOnly: true)).hits.count == 1)
        #expect(engine.search("").hits.isEmpty)
    }

    @Test func editDistanceCountsASwapAsOne() {
        #expect(EditDistance.between("drian", "drain") == 1)
        #expect(EditDistance.between("", "abc") == 3)
        #expect(EditDistance.between("kitten", "sitting") == 3)
    }
}

@Suite struct GroundedAnswerTests {
    private let documents = SearchTests.publicDocuments

    @Test func everyPassageIsVerbatimAndCited() {
        let answer = GroundedAnswerer().answer("dishwasher E21 standing water", from: documents)
        #expect(!answer.citedCardIDs.isEmpty)
        #expect(answer.isFullyGrounded(in: documents.map(\.card)))
        #expect(answer.needsQualifiedPerson)
    }

    @Test func saysWhenEvidenceIsInsufficient() {
        for question in ["how do I rebuild a tractor transmission", "code E77 on a wall oven", ""] {
            #expect(GroundedAnswerer().answer(question, from: documents).outcome == .insufficientEvidence, "\(question)")
        }
    }

    @Test func cardsWithOpenSafetyReportsAreListedButNeverQuoted() {
        let answer = GroundedAnswerer().answer("dryer no heat", from: documents)
        let flagged = documents.filter { $0.evidence.standing == .safetyConcern }.map(\.card.id)
        #expect(answer.withheldCardIDs == flagged)
        #expect(Set(answer.citedCardIDs).isDisjoint(with: flagged))
    }

    @Test func tamperedPassageFailsTheGroundingCheck() throws {
        let answer = GroundedAnswerer().answer("dishwasher E21", from: documents)
        var cards = documents.map(\.card)
        let index = try #require(cards.firstIndex { $0.id == answer.citedCardIDs.first })
        cards.remove(at: index)
        #expect(!answer.isFullyGrounded(in: cards))
    }

    @Test func opinionIsNotPresentedAsConfirmed() {
        let card = makeCard()
        #expect(GroundedAnswerer.basis(EvidenceSummary(card: card, confirmations: [])) == .communityOpinion)
        #expect(GroundedAnswerer.basis(EvidenceSummary(
            card: card, confirmations: [report(card, techA, .workedExactly), report(card, techB, .didNotWork)])) == .disagreement)
    }
}

@Suite struct TextToolTests {
    @Test func draftUsesOnlyTheTechniciansWords() {
        let note = """
        Samplecraft dishwasher showing error code E21 with water in the tub. Checked the hose and it was at 3.5 psi. \
        Tried a new drain pump but it didn't fix it. The real cause was a packed air gap. Cleared the air gap and it drained.
        """
        let draft = FieldNoteDrafter.draft(from: note, knownBrands: ["Samplecraft", "Demovolt"])
        #expect(draft.content.equipment.brand == "Samplecraft")
        #expect(draft.content.errorCode == "E21")
        #expect(draft.content.solution == ["Cleared the air gap and it drained."])
        #expect(draft.content.diagnosticSteps == ["Checked the hose and it was at 3.5 psi."])
        #expect(draft.content.failedAttempts.first?.whyItFailed == "The real cause was a packed air gap.")
        #expect(draft.gaps == [.model])
        let written = [draft.content.problem] + draft.content.solution + draft.content.diagnosticSteps
            + draft.content.failedAttempts.flatMap { [$0.tried, $0.whyItFailed] }
        #expect(written.allSatisfy { note.contains($0) })
    }

    @Test func emptyNoteReportsGapsInsteadOfGuessing() {
        let draft = FieldNoteDrafter.draft(from: "  ", knownBrands: ["Samplecraft"])
        #expect(draft.content == CardContent())
        #expect(draft.gaps == [.brand, .model, .problem, .solution])
    }

    @Test func readsLabelledPlates() {
        let reading = ModelPlateParser.parse(lines: ["SAMPLECRAFT", "MODEL NO. SDW-4200", "SERIAL NO: AB1234567", "120V 60HZ 12A"])
        #expect(reading.modelCandidates == ["SDW-4200"])
        #expect(reading.serialCandidates == ["AB1234567"])
        #expect(reading.needsCarefulCheck)
    }

    @Test func readsPlatesWithTheValueOnTheNextLine() {
        let reading = ModelPlateParser.parse(lines: ["Model", "TR-26F", "S/N", "9988776655"])
        #expect(reading.modelCandidates == ["TR-26F"])
        #expect(reading.serialCandidates == ["9988776655"])
    }

    @Test func ignoresElectricalRatings() {
        #expect(ModelPlateParser.parse(lines: ["120V", "60HZ", "1500W", "115-120V", "Made in Sampleland"]).modelCandidates.isEmpty)
    }
}
