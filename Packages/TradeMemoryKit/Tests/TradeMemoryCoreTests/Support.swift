import Foundation
@testable import TradeMemoryCore

let testNow = Date(timeIntervalSince1970: 1_800_000_000)
let author = EntityID<UserProfile>()
let techA = EntityID<UserProfile>()
let techB = EntityID<UserProfile>()
let expert = EntityID<UserProfile>()
let publicSpace = Space(name: "Community", kind: .publicCommunity, trade: .applianceRepair)

func makeCard(
    _ content: CardContent = CardContent(
        title: "Dishwasher will not drain", problem: "Water in tub",
        equipment: EquipmentRef(brand: "Samplecraft", model: "SDW-4200", category: "Dishwasher"),
        solution: ["Clear the hose"]),
    author who: EntityID<UserProfile> = author, space: EntityID<Space> = publicSpace.id,
    status: KnowledgeCard.Status = .published
) -> KnowledgeCard {
    KnowledgeCard(authorID: who, spaceID: space, status: status, content: content, createdAt: testNow)
}

func report(
    _ card: KnowledgeCard, _ who: EntityID<UserProfile>, _ outcome: FieldOutcome, after seconds: Double = 1,
    model: String = "SDW-4200"
) -> FieldConfirmation {
    FieldConfirmation(
        cardID: card.id, revisionID: card.current.id, technicianID: who, outcome: outcome, modelTested: model,
        note: "note", createdAt: testNow.addingTimeInterval(seconds))
}

/// One user's phone: its own storage and outbox, talking to a shared server.
struct Device {
    let store: InMemoryRecordStore
    let repository: KnowledgeRepository
    let session: Session

    init(user: EntityID<UserProfile>, server: MockServer, store: InMemoryRecordStore = InMemoryRecordStore()) async throws {
        self.store = store
        session = Session(userID: user, token: "test")
        repository = KnowledgeRepository(store: store, server: server, session: session, now: { testNow })
        try await repository.load()
    }
}
