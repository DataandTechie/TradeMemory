import Foundation

public enum SyncOperation: Codable, Sendable, Hashable {
    case createCard(KnowledgeCard)
    /// Carries the version the edit started from, so a merge compares against what the editor really saw.
    case editCard(EntityID<KnowledgeCard>, base: CardRevision, edited: CardRevision)
    case submitForPublishing(EntityID<KnowledgeCard>)
    case confirm(FieldConfirmation)
    case comment(CardComment)
    case report(ContentReport)
    case ask(CommunityQuestion)
    case updateProfile(UserProfile)
}

/// Work waiting to be sent. The identifier doubles as the idempotency key.
public struct OutboxItem: Codable, Sendable, Hashable, Identifiable {
    public enum State: Codable, Sendable, Hashable {
        case waiting
        /// The server refused it. It stays visible until the user acts.
        case rejected(SyncRejection)
    }
    public let id: EntityID<OutboxItem>
    public var operation: SyncOperation
    public let createdAt: Date
    public var attempts: Int
    public var state: State

    public init(
        id: EntityID<OutboxItem> = EntityID(), operation: SyncOperation, createdAt: Date, attempts: Int = 0, state: State = .waiting
    ) {
        self.id = id
        self.operation = operation
        self.createdAt = createdAt
        self.attempts = attempts
        self.state = state
    }
}

public enum SyncRejection: String, Codable, Sendable, Hashable { case notPermitted, notFound, invalid }

public enum SyncError: Error, Sendable, Equatable {
    case offline
    case rejected(SyncRejection)
    /// The card moved on since the edit began. Carries the current server copy.
    case staleRevision(KnowledgeCard)
}

/// Shared data the server returns for one signed-in user, already limited to what they may read.
public struct RemoteSnapshot: Codable, Sendable {
    public var profiles: [UserProfile]
    public var spaces: [Space]
    public var memberships: [Membership]
    public var cards: [KnowledgeCard]
    public var confirmations: [FieldConfirmation]
    public var reviews: [ExpertReview]
    public var comments: [CardComment]
    public var questions: [CommunityQuestion]
    public var playbooks: [Playbook]
    /// Only unsafe-content reports are shared, without the reporter's details, so cards can show a warning.
    public var safetyReports: [ContentReport]

    public init(
        profiles: [UserProfile] = [], spaces: [Space] = [], memberships: [Membership] = [], cards: [KnowledgeCard] = [],
        confirmations: [FieldConfirmation] = [], reviews: [ExpertReview] = [], comments: [CardComment] = [],
        questions: [CommunityQuestion] = [], playbooks: [Playbook] = [], safetyReports: [ContentReport] = []
    ) {
        self.profiles = profiles
        self.spaces = spaces
        self.memberships = memberships
        self.cards = cards
        self.confirmations = confirmations
        self.reviews = reviews
        self.comments = comments
        self.questions = questions
        self.playbooks = playbooks
        self.safetyReports = safetyReports
    }
}

public protocol KnowledgeServer: Sendable {
    func fetch(for session: Session) async throws -> RemoteSnapshot
    /// Must be idempotent on `item.id`: a retry after a lost response cannot apply twice.
    func apply(_ item: OutboxItem, session: Session) async throws
}

// MARK: - Local storage

public struct StoredRecord: Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case profile, space, membership, card, confirmation, review, comment, question, playbook, safetyReport
        case equipment, playbookRun, outbox, conflict, preferences

        /// Made on this device or waiting to be sent. A refresh from the server must not replace these.
        var isLocalOnly: Bool {
            switch self {
            case .equipment, .playbookRun, .outbox, .conflict, .preferences: true
            default: false
            }
        }
    }
    public let kind: Kind
    public let key: String
    public let payload: Data
    public init(kind: Kind, key: String, payload: Data) {
        self.kind = kind
        self.key = key
        self.payload = payload
    }
}

public struct RecordKey: Sendable, Hashable {
    public let kind: StoredRecord.Kind
    public let key: String
    public init(kind: StoredRecord.Kind, key: String) {
        self.kind = kind
        self.key = key
    }
}

public protocol RecordStore: Sendable {
    func loadAll() async throws -> [StoredRecord]
    /// All or nothing: a report and its outbox entry are saved together or not at all.
    func commit(upserts: [StoredRecord], deletes: [RecordKey]) async throws
    func eraseEverything() async throws
}

public actor InMemoryRecordStore: RecordStore {
    private var records: [RecordKey: StoredRecord] = [:]
    public init() {}
    public func loadAll() -> [StoredRecord] { Array(records.values) }
    public func commit(upserts: [StoredRecord], deletes: [RecordKey]) {
        deletes.forEach { records[$0] = nil }
        upserts.forEach { records[RecordKey(kind: $0.kind, key: $0.key)] = $0 }
    }
    public func eraseEverything() { records.removeAll() }
}
