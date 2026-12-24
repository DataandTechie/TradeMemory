import Foundation
import Testing
@testable import TradeMemoryCore

@Suite struct MergeTests {
    private let base = CardContent(
        title: "T", problem: "P", symptoms: ["a", "b"], solution: ["1", "2"],
        warnings: [SafetyWarning(hazard: .electrical, text: "Off")], tags: ["x"])

    private func edited(_ change: (inout CardContent) -> Void) -> CardContent {
        var copy = base
        change(&copy)
        return copy
    }

    @Test func separateFieldsMergeCleanly() {
        let (merged, conflicts) = ThreeWayMerge.merge(
            base: base, mine: edited { $0.title = "Mine" }, theirs: edited { $0.problem = "Theirs" })
        #expect(conflicts.isEmpty)
        #expect(merged.title == "Mine" && merged.problem == "Theirs")
    }

    @Test func differentProcedureEditsAlwaysNeedAPerson() {
        let (merged, conflicts) = ThreeWayMerge.merge(
            base: base, mine: edited { $0.solution.append("3") }, theirs: edited { $0.solution.insert("0", at: 0) })
        #expect(conflicts == [.solution])
        #expect(merged.solution == ["0", "1", "2"])
    }

    @Test func listsKeepBothAdditionsAndHonourRemovals() {
        let (merged, conflicts) = ThreeWayMerge.merge(
            base: base, mine: edited { $0.symptoms = ["b", "mine"] }, theirs: edited { $0.symptoms = ["a", "b", "theirs"] })
        #expect(conflicts.isEmpty)
        #expect(merged.symptoms == ["b", "theirs", "mine"])
    }

    @Test func aWarningIsNeverLostInAMerge() {
        let gas = SafetyWarning(hazard: .gas, text: "Gas"), hot = SafetyWarning(hazard: .heat, text: "Hot")
        let (merged, _) = ThreeWayMerge.merge(
            base: base, mine: edited { $0.warnings = [gas] }, theirs: edited { $0.warnings.append(hot) })
        #expect(Set(merged.warnings) == Set(base.warnings + [gas, hot]))
    }

    @Test func failedAttemptsMergeByIdentity() {
        let shared = FailedAttempt(tried: "shared"), mine = FailedAttempt(tried: "mine"), theirs = FailedAttempt(tried: "theirs")
        let start = edited { $0.failedAttempts = [shared] }
        var a = start, b = start
        a.failedAttempts = [shared, mine]
        b.failedAttempts = [shared, theirs]
        let (merged, conflicts) = ThreeWayMerge.merge(base: start, mine: a, theirs: b)
        #expect(conflicts.isEmpty)
        #expect(merged.failedAttempts.map(\.tried) == ["shared", "theirs", "mine"])
    }
}

@Suite struct SyncTests {
    let company = Space(name: "Co", kind: .companyWorkspace, trade: .applianceRepair)

    /// One shared company card that two members, both allowed to edit, can work on.
    private func setUp() -> (MockServer, KnowledgeCard) {
        let card = makeCard(space: company.id)
        return (MockServer(data: RemoteSnapshot(
            spaces: [company, publicSpace],
            memberships: [
                Membership(userID: author, spaceID: company.id, role: .technician),
                Membership(userID: expert, spaceID: company.id, role: .expert),
            ], cards: [card]), now: { testNow }), card)
    }

    @Test func offlineReportSurvivesRestartAndIsSentOnce() async throws {
        let (server, card) = setUp()
        let store = InMemoryRecordStore()
        let phone = try await Device(user: expert, server: server, store: store)
        await phone.repository.sync()
        await server.setReachable(false)
        try await phone.repository.confirm(card.id, outcome: .workedExactly, modelTested: "SDW-4200", note: "")
        await phone.repository.sync()
        #expect(await phone.repository.syncStatus().isOffline)
        #expect(await phone.repository.card(card.id)?.evidence.successfulTechnicians == 1)

        let restarted = try await Device(user: expert, server: server, store: store)
        #expect(await restarted.repository.syncStatus().waiting == 1)
        await server.setReachable(true)
        await server.loseNextResponse()
        await restarted.repository.sync()
        await restarted.repository.sync()
        #expect(await server.confirmations().count == 1)
        #expect(await restarted.repository.syncStatus().waiting == 0)
    }

    @Test func editsToDifferentFieldsAreCombined() async throws {
        let (server, card) = setUp()
        let mine = try await Device(user: author, server: server), theirs = try await Device(user: expert, server: server)
        await mine.repository.sync()
        await theirs.repository.sync()
        var a = card.content, b = card.content
        a.title = "Clearer title"
        b.tools = ["Flashlight"]
        try await theirs.repository.edit(card.id, content: b, changeNote: "Tools")
        await theirs.repository.sync()
        try await mine.repository.edit(card.id, content: a, changeNote: "Title")
        await mine.repository.sync()
        let result = try #require(await server.cards().first)
        #expect(result.content.title == "Clearer title" && result.content.tools == ["Flashlight"])
        #expect(result.revisions.count == 3)
        #expect(await mine.repository.syncStatus().conflicts.isEmpty)
    }

    @Test func clashingEditsKeepBothTextsUntilAPersonChooses() async throws {
        let (server, card) = setUp()
        let mine = try await Device(user: author, server: server), theirs = try await Device(user: expert, server: server)
        await mine.repository.sync()
        await theirs.repository.sync()
        var a = card.content, b = card.content
        a.solution = ["Mine"]
        b.solution = ["Theirs"]
        try await theirs.repository.edit(card.id, content: b, changeNote: "")
        await theirs.repository.sync()
        try await mine.repository.edit(card.id, content: a, changeNote: "")
        await mine.repository.sync()
        #expect(await server.cards().first?.content.solution == ["Theirs"])

        let restarted = try await Device(user: author, server: server, store: mine.store)
        let conflict = try #require(await restarted.repository.syncStatus().conflicts.first)
        #expect(conflict.mine.content.solution == ["Mine"] && conflict.theirs.content.solution == ["Theirs"])
        try await restarted.repository.resolve(conflict.id, keepingMine: [.solution])
        await restarted.repository.sync()
        #expect(await server.cards().first?.content.solution == ["Mine"])
        #expect(await server.cards().first?.revisions.map(\.content.solution) == [["Clear the hose"], ["Theirs"], ["Mine"]])
        #expect(await restarted.repository.syncStatus().conflicts.isEmpty)
    }

    /// The second queued edit has a version number equal to the server's, but a different parent.
    @Test func aChainOfOfflineEditsCannotOverwriteSomeoneElse() async throws {
        let (server, card) = setUp()
        let mine = try await Device(user: author, server: server), theirs = try await Device(user: expert, server: server)
        await mine.repository.sync()
        await theirs.repository.sync()
        var b = card.content
        b.solution = ["Theirs"]
        b.problem = "Their problem text"
        try await theirs.repository.edit(card.id, content: b, changeNote: "")
        await theirs.repository.sync()

        var a = card.content
        a.solution = ["Mine"]
        try await mine.repository.edit(card.id, content: a, changeNote: "")
        a.tags = ["mine"]
        try await mine.repository.edit(card.id, content: a, changeNote: "")
        await mine.repository.sync()

        let content = try #require(await server.cards().first?.content)
        #expect(content.solution == ["Theirs"] && content.problem == "Their problem text" && content.tags == ["mine"])
        #expect(await mine.repository.syncStatus().conflicts.map(\.fields) == [[.solution]])
    }

    @Test func refusedWorkStaysVisible() async throws {
        let (server, card) = setUp()
        let phone = try await Device(user: expert, server: server)
        await phone.repository.sync()
        await server.suspend(expert)
        try await phone.repository.saveProfile(UserProfile(id: expert, displayName: "E", joinedAt: testNow))
        await phone.repository.sync()
        await server.suspend(expert)
        try await phone.repository.confirm(card.id, outcome: .didNotWork, modelTested: "", note: "Still floods")
        await phone.repository.sync()
        let status = await phone.repository.syncStatus()
        #expect(status.rejected.count == 1 && !status.isOffline)
        #expect(await phone.repository.me()?.isSuspended == true)
        try await phone.repository.discardRejected(status.rejected[0].id)
        await phone.repository.sync()
        #expect(await phone.repository.confirmations(for: card.id).isEmpty)
    }

    @Test func outsidersReceiveNothingFromAPrivateSpace() async throws {
        let (server, card) = setUp()
        let outsider = try await Device(user: techB, server: server)
        await outsider.repository.sync()
        #expect(await outsider.store.loadAll().allSatisfy { $0.kind != .card && $0.kind != .membership })
        let probe = OutboxItem(operation: .confirm(report(card, techB, .workedExactly)), createdAt: testNow)
        await #expect(throws: SyncError.rejected(.notFound)) { try await server.apply(probe, session: outsider.session) }
    }

    @Test func losingMembershipRemovesPrivateCardsFromThePhone() async throws {
        let (server, card) = setUp()
        let store = InMemoryRecordStore()
        let phone = try await Device(user: expert, server: server, store: store)
        await phone.repository.sync()
        #expect(await phone.repository.card(card.id) != nil)
        let removed = MockServer(data: RemoteSnapshot(spaces: [company, publicSpace], cards: [card]))
        let after = try await Device(user: expert, server: removed, store: store)
        await after.repository.sync()
        #expect(await store.loadAll().allSatisfy { $0.kind != .card })
    }

    @Test func serverIgnoresForgedStatusAndVerification() async throws {
        let (server, _) = setUp()
        let session = Session(userID: techB, token: "t")
        let forged = makeCard(author: techB, status: .published)
        await #expect(throws: SyncError.rejected(.notPermitted)) {
            try await server.apply(OutboxItem(operation: .createCard(forged), createdAt: testNow), session: session)
        }
        let profile = UserProfile(
            id: techB, displayName: "B",
            qualifications: [Qualification(title: "Q", trade: .hvac, status: .verified)], joinedAt: testNow)
        try await server.apply(OutboxItem(operation: .updateProfile(profile), createdAt: testNow), session: session)
        #expect(try await server.fetch(for: session).profiles.first?.qualifications.first?.status == .selfReported)
    }

    @Test func unsafeReportFlagsTheCardAtOnceAndHidesTheReporter() async throws {
        let (server, card) = setUp()
        let phone = try await Device(user: expert, server: server), other = try await Device(user: author, server: server)
        await phone.repository.sync()
        try await phone.repository.report(card.id, reason: .unsafeInstructions, details: "Secret detail")
        #expect(await phone.repository.card(card.id)?.evidence.standing == .safetyConcern)
        await phone.repository.sync()
        await other.repository.sync()
        #expect(await other.repository.card(card.id)?.evidence.standing == .safetyConcern)
        let seen = try await server.fetch(for: other.session).safetyReports
        #expect(seen.first?.reporterID != expert && seen.first?.details == "")
    }

    @Test func draftToPublishedFollowsTheRulesOnBothSides() async throws {
        let (server, _) = setUp()
        let phone = try await Device(user: author, server: server)
        await phone.repository.sync()
        let empty = try await phone.repository.createDraft(CardContent(title: "Only a title"), in: publicSpace.id)
        let decision = try await phone.repository.submitForPublishing(empty.id)
        #expect(decision == .blocked([.missingProblem, .missingEquipment, .missingSolution]))
        let good = try await phone.repository.createDraft(makeCard().content, in: publicSpace.id)
        #expect(try await phone.repository.submitForPublishing(good.id) == .publish)
        await phone.repository.sync()
        let stored = await server.cards()
        #expect(stored.first { $0.id == good.id }?.status == .published)
        #expect(stored.first { $0.id == empty.id }?.status == .draft)
    }

    @Test func exportHoldsMyDataOnlyAndEraseLeavesNothing() async throws {
        let server = MockServer(data: SampleData.snapshot(now: testNow))
        let phone = try await Device(user: SampleData.currentUserID, server: server)
        await phone.repository.sync()
        let record = EquipmentRecord(
            ownerID: SampleData.currentUserID, equipment: EquipmentRef(brand: "Testora", model: "TR-1", category: "Refrigerator"),
            serialNumber: "SER123", createdAt: testNow)
        try await phone.repository.saveEquipment(record)
        let text = String(decoding: try await phone.repository.exportData(), as: UTF8.self)
        #expect(text.contains("SER123") && !text.contains("Rosa"))
        try await phone.repository.eraseLocalData()
        #expect(await phone.store.loadAll().isEmpty)
    }

    @Test func sampleUserNeverSeesAnotherCompany() async throws {
        let phone = try await Device(user: SampleData.currentUserID, server: MockServer(data: SampleData.snapshot(now: testNow)))
        await phone.repository.sync()
        let all = await phone.repository.documents(in: .everything)
        #expect(all.count == 9)
        #expect(!all.contains { $0.card.spaceID == SampleData.otherCompanySpaceID })
        #expect(await phone.repository.documents(in: .publicOnly).count == 8)
        #expect(await phone.store.loadAll().allSatisfy { !String(decoding: $0.payload, as: UTF8.self).contains("CONFIDENTIAL") })
    }

    @Test func mockServerKeepsItsStateBetweenLaunches() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let phone = try await Device(user: SampleData.currentUserID, server: MockServer(data: SampleData.snapshot(now: testNow), file: file))
        await phone.repository.sync()
        let draft = try await phone.repository.createDraft(CardContent(title: "Kept"), in: SampleData.companySpaceID)
        await phone.repository.sync()
        #expect(await MockServer(data: RemoteSnapshot(), file: file).cards().contains { $0.id == draft.id })
    }

    @Test func sampleCardsPassThePublishingRules() {
        let snapshot = SampleData.snapshot(now: testNow)
        for card in snapshot.cards where card.spaceID == SampleData.publicSpaceID {
            if case .blocked(let issues) = PublishingRules.evaluate(card.content, isPrivateSpace: false) {
                Issue.record("\(card.content.title): \(issues)")
            }
        }
    }
}
