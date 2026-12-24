import Foundation
import Testing
@testable import TradeMemoryCore
@testable import TradeMemoryFeatures

private let testNow = Date(timeIntervalSince1970: 1_800_000_000)

private actor FailingAuth: AuthService {
    func requestEmailCode(for email: String) async throws {}
    func signIn(_ method: SignInMethod) async throws -> Session { throw AuthError.invalidCode }
    func signOut(_ session: Session) async {}
    func deleteAccount(_ session: Session) async throws { throw AuthError.unavailable }
}

@MainActor
private struct Harness {
    let server = MockServer(data: SampleData.snapshot(now: testNow), now: { testNow })
    let store = InMemoryRecordStore()
    let vault: InMemorySessionVault
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let app: AppModel

    init(signedIn: Bool = false, auth: (any AuthService)? = nil) {
        vault = InMemorySessionVault(session: signedIn ? Session(userID: SampleData.currentUserID, token: "t") : nil)
        app = AppModel(dependencies: AppDependencies(
            auth: auth ?? MockAuthService(userID: SampleData.currentUserID), vault: vault, store: store,
            media: FileMediaStore(directory: folder), server: server, now: { testNow }))
    }

    /// Signs in, completes onboarding and returns a synced workspace.
    func onboarded() async throws -> Workspace {
        await app.signedIn(Session(userID: SampleData.currentUserID, token: "t"))
        guard case .onboarding(let workspace) = app.phase else { throw AuthError.unavailable }
        let model = OnboardingModel(workspace: workspace, countryCode: "US", languageCode: "en")
        model.displayName = "Sam"
        model.acceptsSafetyRules = true
        model.acceptsContentRules = true
        while await !model.advance() { if model.saveFailed { throw AuthError.unavailable } }
        app.finishOnboarding()
        await workspace.repository.sync()
        return workspace
    }
}

@MainActor
@Suite struct FeatureTests {
    @Test func firstLaunchShowsSignInThenOnboardingThenHome() async throws {
        let harness = Harness()
        await harness.app.start()
        guard case .signedOut = harness.app.phase else { Issue.record("Expected signed out"); return }
        let signIn = SignInModel(auth: harness.app.dependencies.auth) { await harness.app.signedIn($0) }
        signIn.email = "not-an-email"
        await signIn.requestCode()
        #expect(signIn.error == .invalidEmail && signIn.step == .chooseMethod)
        signIn.email = "tech@example.com"
        await signIn.requestCode()
        signIn.code = "123456"
        await signIn.submitCode()
        #expect(signIn.error == .invalidCode)
        signIn.code = MockAuthService.developmentCode
        await signIn.submitCode()
        guard case .onboarding = harness.app.phase else { Issue.record("Expected onboarding"); return }
        _ = try await harness.onboarded()
        guard case .ready = harness.app.phase else { Issue.record("Expected ready"); return }
        #expect(await harness.vault.load() != nil)
    }

    @Test func onboardingRequiresNameAndBothRules() async throws {
        let harness = Harness(signedIn: true)
        await harness.app.start()
        guard case .onboarding(let workspace) = harness.app.phase else { Issue.record("Expected onboarding"); return }
        let model = OnboardingModel(workspace: workspace, countryCode: "US", languageCode: "en")
        model.countryCode = "CA"
        #expect(model.measurement == .metric)
        _ = await model.advance()
        _ = await model.advance()
        #expect(model.step == .profile && !model.canContinue)
        model.displayName = "Sam"
        _ = await model.advance()
        model.acceptsSafetyRules = true
        #expect(!model.canContinue)
        #expect(await workspace.repository.me() == nil)
    }

    @Test func returningTechnicianOpensOffline() async throws {
        let harness = Harness()
        _ = try await harness.onboarded()
        await harness.server.setReachable(false)
        let relaunched = AppModel(dependencies: harness.app.dependencies)
        await relaunched.start()
        guard case .ready(let workspace) = relaunched.phase else { Issue.record("Expected ready"); return }
        let feed = FeedModel(workspace: workspace)
        await feed.reload()
        #expect(!feed.items.isEmpty && feed.questions.count == 2)
    }

    @Test func fieldReportRequiresAnExplanationWhenItDidNotSimplyWork() async throws {
        let workspace = try await Harness().onboarded()
        let detail = CardDetailModel(cardID: SampleData.snapshot(now: testNow).cards[3].id, workspace: workspace)
        await detail.reload()
        let card = try #require(detail.document?.card)
        let before = try #require(detail.document?.evidence.successfulTechnicians)
        let form = FieldReportModel(card: card, workspace: workspace)
        #expect(!form.canSubmit)
        form.outcome = .workedWithModification
        #expect(form.needsNote && !form.canSubmit)
        form.note = "Used a longer hose"
        #expect(await form.submit())
        await detail.reload()
        #expect(detail.document?.evidence.successfulTechnicians == before + 1)
    }

    @Test func voiceNoteBecomesAPrivateDraftThenAnEditedCard() async throws {
        let workspace = try await Harness().onboarded()
        let capture = CaptureModel(workspace: workspace)
        capture.note = "Demovolt dryer squeals. Tried new rollers but it didn't help. Replaced the idler pulley."
        let editor = await capture.makeEditor()
        await editor.prepare()
        #expect(editor.content.equipment.brand == "Demovolt")
        #expect(editor.spaceID == SampleData.companySpaceID)
        editor.parts = "Idler pulley | X-1\nBelt"
        let id = try #require(await editor.save())
        let saved = try #require(await workspace.repository.card(id)?.card)
        #expect(saved.status == .draft && saved.content.failedAttempts.count == 1)
        #expect(saved.content.parts == [Part(name: "Idler pulley", partNumber: "X-1"), Part(name: "Belt")])

        let second = CardEditorModel(purpose: .edit(id), content: saved.content, workspace: workspace)
        #expect(second.assembled == saved.content)
        second.content.title = "Dryer squeals"
        #expect(await second.save() == id)
        #expect(await workspace.repository.card(id)?.card.revisions.count == 2)
    }

    @Test func searchKeepsPublicAndPrivateKnowledgeApart() async throws {
        let workspace = try await Harness().onboarded()
        let model = SearchModel(workspace: workspace)
        await model.prepare()
        #expect(model.privateSpaces.map(\.id) == [SampleData.companySpaceID])
        model.query = "dishwasher drain hose clamps"
        await model.search()
        #expect(!model.results.hits.contains { $0.card.spaceID != SampleData.publicSpaceID })
        #expect(model.answer != nil)
        model.scope = .space(SampleData.companySpaceID)
        await model.search()
        #expect(model.results.hits.map(\.card.content.title) == ["Van stock list for dishwasher drain calls"])
        #expect(model.answer?.citedCardIDs.count == 1)
    }

    @Test func blockingAnAuthorRemovesTheirCards() async throws {
        let workspace = try await Harness().onboarded()
        let detail = CardDetailModel(cardID: SampleData.snapshot(now: testNow).cards[0].id, workspace: workspace)
        await detail.reload()
        await detail.blockAuthor()
        await detail.reload()
        #expect(detail.isMissing)
    }

    @Test func equipmentFindsCardsForTheSameModelFirst() async throws {
        let workspace = try await Harness().onboarded()
        let model = EquipmentModel(workspace: workspace)
        let ref = EquipmentRef(brand: "samplecraft", model: "sdw 4100", category: "Dishwasher")
        #expect(await model.add(ref, serial: "", nickname: "Unit 4"))
        let record = try #require(await workspace.repository.equipment().first)
        let related = await model.relatedCards(for: record)
        #expect(related.count >= 2 && related.allSatisfy { $0.card.content.equipment.brand == "Samplecraft" })
    }

    @Test func playbookProgressIsSavedAtEveryStep() async throws {
        let workspace = try await Harness().onboarded()
        let playbook = try #require(await workspace.repository.playbooks().first)
        let model = PlaybookRunModel(playbook: playbook, resuming: nil, workspace: workspace)
        await model.complete(playbook.steps[0])
        #expect(model.problem == .safetyChecksIncomplete)
        await model.confirmSafetyCheck(0)
        await model.confirmSafetyCheck(1)
        await model.complete(playbook.steps[0])
        #expect(model.problem == .photoRequired)
        await model.attachPhoto(Data([1]), to: playbook.steps[0])
        await model.complete(playbook.steps[0])
        #expect(model.problem == nil)
        #expect(await workspace.repository.runs().first?.completedSteps.count == 1)
    }

    @Test func deletingTheAccountErasesTheDeviceOnlyAfterTheServerAgrees() async throws {
        let failing = Harness(auth: FailingAuth())
        _ = try await failing.onboarded()
        await #expect(throws: AuthError.unavailable) { try await failing.app.deleteAccount() }
        #expect(await !failing.store.loadAll().isEmpty)

        let harness = Harness()
        let workspace = try await harness.onboarded()
        _ = try await workspace.media.save(Data([1]), kind: .photo, fileExtension: "jpg")
        try await harness.app.deleteAccount()
        #expect(await harness.store.loadAll().isEmpty)
        #expect(await harness.vault.load() == nil)
        #expect(!FileManager.default.fileExists(atPath: harness.folder.path))
    }

    @Test func mediaNamesCannotEscapeTheirDirectory() async throws {
        let store = FileMediaStore(directory: FileManager.default.temporaryDirectory)
        await #expect(throws: MediaError.invalidFileName) {
            _ = try await store.url(for: MediaRef(kind: .photo, fileName: "../secret"))
        }
    }
}
