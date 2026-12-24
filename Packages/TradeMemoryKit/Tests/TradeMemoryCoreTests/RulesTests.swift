import Foundation
import Testing
@testable import TradeMemoryCore

@Suite struct PermissionTests {
    let company = Space(name: "Co", kind: .companyWorkspace, trade: .applianceRepair)

    private func context(_ user: EntityID<UserProfile>, _ role: Role? = nil, blocked: Set<EntityID<UserProfile>> = [], suspended: Bool = false) -> ViewerContext {
        ViewerContext(
            userID: user, spaces: [company, publicSpace],
            memberships: role.map { [Membership(userID: user, spaceID: company.id, role: $0)] } ?? [],
            blockedUserIDs: blocked, isSuspended: suspended)
    }

    @Test func outsidersCannotReadPrivateCards() {
        let card = makeCard(space: company.id)
        #expect(!context(techA).canRead(card))
        #expect(context(techA, .viewer).canRead(card))
    }

    @Test func publicScopeExcludesPrivateCardsEvenForMembers() {
        let cards = [makeCard(space: company.id), makeCard()]
        let member = context(techA, .owner)
        #expect(member.readable(cards, in: .publicOnly).map(\.id) == [cards[1].id])
        #expect(member.readable(cards, in: .space(company.id)).map(\.id) == [cards[0].id])
        #expect(member.readable(cards, in: .everything).count == 2)
    }

    @Test func someoneElsesMembershipGrantsNothing() {
        let viewer = ViewerContext(
            userID: techB, spaces: [company], memberships: [Membership(userID: techA, spaceID: company.id, role: .owner)])
        #expect(viewer.role(in: company.id) == nil)
    }

    @Test func draftsReviewsAndRemovedCards() {
        #expect(!context(techA).canRead(makeCard(status: .draft)))
        #expect(context(author).canRead(makeCard(status: .draft)))
        #expect(!context(techA).canRead(makeCard(status: .inReview)))
        #expect(context(techA, .expert).canRead(makeCard(space: company.id, status: .inReview)))
        #expect(!context(author).canRead(makeCard(status: .removed)))
    }

    @Test func rolesAreLimited() {
        let card = makeCard(space: company.id)
        #expect(!context(techA, .technician).canEdit(card))
        #expect(context(techA, .expert).canEdit(card))
        #expect(!context(techA, .viewer).can(.comment, in: company.id))
        #expect(!context(techA, .expert).can(.publishPublicly, in: company.id))
        #expect(!context(techA, .admin).can(.deleteSpace, in: company.id))
    }

    @Test func suspendedPeopleCanOnlyRead() {
        let viewer = context(author, .owner, suspended: true)
        #expect(viewer.canRead(makeCard()))
        #expect(!viewer.canEdit(makeCard()))
        #expect(!viewer.can(.confirm, in: publicSpace.id))
    }

    @Test func blockedAuthorsDisappear() { #expect(!context(techA, blocked: [author]).canRead(makeCard())) }
}

@Suite struct PublishingTests {
    private func content(_ solution: String, warnings: [SafetyWarning] = [], problem: String = "Water in tub") -> CardContent {
        CardContent(
            title: "Title", problem: problem, equipment: EquipmentRef(brand: "Demovolt", model: "D1", category: "Dryer"),
            solution: [solution], warnings: warnings)
    }

    @Test func emptyCardListsEveryGap() {
        #expect(PublishingRules.evaluate(CardContent(), isPrivateSpace: false)
            == .blocked([.missingTitle, .missingProblem, .missingEquipment, .missingSolution]))
    }

    @Test func unsolvedCardMayBePublishedWhenItRecordsAFailure() {
        var card = content("")
        card.failedAttempts = [FailedAttempt(tried: "Replaced the keypad")]
        #expect(PublishingRules.evaluate(card, isPrivateSpace: false) == .publish)
    }

    @Test func electricalWorkNeedsAWarning() {
        let text = "Measure voltage at the terminal"
        #expect(PublishingRules.evaluate(content(text), isPrivateSpace: false) == .blocked([.missingWarning(.electrical)]))
        #expect(PublishingRules.evaluate(
            content(text, warnings: [SafetyWarning(hazard: .electrical, text: "Power off")]), isPrivateSpace: false) == .publish)
    }

    @Test func gasAlwaysGoesToReview() {
        let card = content("Replace the gas valve", warnings: [SafetyWarning(hazard: .gas, text: "Shut off gas")])
        #expect(PublishingRules.evaluate(card, isPrivateSpace: false) == .needsExpertReview(.gasOrRefrigerant))
        #expect(PublishingRules.evaluate(card, isPrivateSpace: true) == .needsExpertReview(.gasOrRefrigerant))
    }

    @Test(arguments: ["Bypass the thermal fuse with a wire", "Jumper the door switch and run it", "Disable the lid lock"])
    func defeatingAProtectiveDeviceGoesToReview(step: String) {
        let card = content(step, warnings: [SafetyWarning(hazard: .electrical, text: "Power off")])
        #expect(PublishingRules.evaluate(card, isPrivateSpace: false) == .needsExpertReview(.possibleSafetyBypass))
    }

    @Test func customerDetailsBlockPublicButNotPrivateCards() {
        let card = content("Clear the hose", problem: "Customer at 42 Maple Street, call 555-010-1234, serial no. AB123456, pat@example.com")
        #expect(PublishingRules.evaluate(card, isPrivateSpace: false) == .blocked([
            .privateDetails(.email), .privateDetails(.phoneNumber), .privateDetails(.streetAddress), .privateDetails(.serialNumber),
        ]))
        #expect(PublishingRules.evaluate(card, isPrivateSpace: true) == .publish)
    }

    @Test(arguments: ["Fault clears after 35 minutes at 120 volts", "Model SDW-4200 code E21", "Wait 10 Minutes"])
    func ordinaryRepairTextIsNotPrivate(text: String) { #expect(PrivacyScanner.findings(in: text).isEmpty) }

    @Test func safetyFeaturesAreFree() {
        for feature in [Feature.safetyWarnings, .reportUnsafeContent, .fieldReports, .exportData, .deleteAccount] {
            #expect(Plan.allCases.allSatisfy(feature.isIncluded))
        }
        #expect(!Feature.privateTeamSpace.isIncluded(in: .professional))
    }
}

@Suite struct PlaybookTests {
    private func makeRun(approval: Bool = true) -> PlaybookRun {
        let playbook = Playbook(
            authorID: expert, spaceID: publicSpace.id, title: "P", summary: "", tools: [],
            safetyChecks: [SafetyWarning(hazard: .electrical, text: "Power off")],
            steps: [
                Playbook.Step(title: "One", instructions: "", requiresPhoto: true), Playbook.Step(title: "Two", instructions: ""),
            ], requiresSeniorApproval: approval)
        return PlaybookRun(playbook: playbook, technicianID: techA, startedAt: testNow)
    }

    @Test func safetyChecksOrderAndPhotosAreEnforced() throws {
        var run = makeRun()
        let (one, two) = (run.playbook.steps[0].id, run.playbook.steps[1].id)
        #expect(throws: PlaybookRun.StepError.safetyChecksIncomplete) { try run.complete(one) }
        run.confirmSafetyCheck(at: 0)
        #expect(throws: PlaybookRun.StepError.previousStepsIncomplete) { try run.complete(two) }
        #expect(throws: PlaybookRun.StepError.photoRequired) { try run.complete(one) }
        try run.attachPhoto(MediaRef(kind: .photo, fileName: "a.jpg"), to: one)
        try run.complete(one)
        #expect(throws: PlaybookRun.StepError.stepsIncomplete) { try run.finish(notes: "") }
        try run.complete(two)
        try run.finish(notes: "Done")
        #expect(run.state == .awaitingApproval)
    }

    @Test func approvalNeedsAnotherQualifiedPerson() throws {
        var run = makeRun()
        run.confirmSafetyCheck(at: 0)
        try run.attachPhoto(MediaRef(kind: .photo, fileName: "a.jpg"), to: run.playbook.steps[0].id)
        for step in run.playbook.steps { try run.complete(step.id) }
        try run.finish(notes: "")
        #expect(throws: PlaybookRun.StepError.notAllowedToApprove) { try run.approve(by: techA, role: .owner) }
        #expect(throws: PlaybookRun.StepError.notAllowedToApprove) { try run.approve(by: techB, role: .technician) }
        try run.approve(by: expert, role: .expert)
        #expect(run.state == .completed)
    }
}
