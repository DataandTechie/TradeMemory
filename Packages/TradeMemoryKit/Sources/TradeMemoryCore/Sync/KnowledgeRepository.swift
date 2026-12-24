import Foundation

public struct LocalPreferences: Codable, Sendable, Hashable {
    public var follows = FollowList()
    public var blockedUserIDs: Set<EntityID<UserProfile>> = []
    public init() {}
}

public struct SyncStatus: Sendable, Hashable {
    public var waiting = 0
    public var rejected: [OutboxItem] = []
    public var conflicts: [MergeConflict] = []
    public var lastSyncedAt: Date?
    public var isOffline = false
    public init() {}
}

public enum RepositoryError: Error, Equatable, Sendable { case notPermitted, notFound, noteRequired, emptyText }

/// The single source of truth on the device. Writes land locally first, together with their outbox entry.
public actor KnowledgeRepository {
    private struct State {
        var profiles: [EntityID<UserProfile>: UserProfile] = [:]
        var spaces: [EntityID<Space>: Space] = [:]
        var memberships: [Membership] = []
        var cards: [EntityID<KnowledgeCard>: KnowledgeCard] = [:]
        var confirmations: [EntityID<FieldConfirmation>: FieldConfirmation] = [:]
        var reviews: [EntityID<ExpertReview>: ExpertReview] = [:]
        var comments: [EntityID<CardComment>: CardComment] = [:]
        var questions: [EntityID<CommunityQuestion>: CommunityQuestion] = [:]
        var playbooks: [EntityID<Playbook>: Playbook] = [:]
        var safetyReports: [EntityID<ContentReport>: ContentReport] = [:]
        var equipment: [EntityID<EquipmentRecord>: EquipmentRecord] = [:]
        var runs: [EntityID<PlaybookRun>: PlaybookRun] = [:]
        var outbox: [EntityID<OutboxItem>: OutboxItem] = [:]
        var conflicts: [EntityID<MergeConflict>: MergeConflict] = [:]
        var preferences = LocalPreferences()
    }

    private let store: any RecordStore
    private let server: any KnowledgeServer
    private let session: Session
    private let now: @Sendable () -> Date
    private var state = State()
    private var lastSyncedAt: Date?
    private var isOffline = false
    private var runningSync: Task<Void, Never>?
    private var isClosed = false
    private var syncRequestedDuringSync = false
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

    public nonisolated var userID: EntityID<UserProfile> { session.userID }

    public init(
        store: any RecordStore, server: any KnowledgeServer, session: Session,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.server = server
        self.session = session
        self.now = now
    }

    // MARK: Loading and change notices

    public func load() async throws {
        var loaded = State()
        for record in try await store.loadAll() {
            switch record.kind {
            case .profile: try Self.insert(record, into: &loaded.profiles)
            case .space: try Self.insert(record, into: &loaded.spaces)
            case .membership: loaded.memberships.append(try Coding.decode(record.payload))
            case .card: try Self.insert(record, into: &loaded.cards)
            case .confirmation: try Self.insert(record, into: &loaded.confirmations)
            case .review: try Self.insert(record, into: &loaded.reviews)
            case .comment: try Self.insert(record, into: &loaded.comments)
            case .question: try Self.insert(record, into: &loaded.questions)
            case .playbook: try Self.insert(record, into: &loaded.playbooks)
            case .safetyReport: try Self.insert(record, into: &loaded.safetyReports)
            case .equipment: try Self.insert(record, into: &loaded.equipment)
            case .playbookRun: try Self.insert(record, into: &loaded.runs)
            case .outbox: try Self.insert(record, into: &loaded.outbox)
            case .conflict: try Self.insert(record, into: &loaded.conflicts)
            case .preferences: loaded.preferences = try Coding.decode(record.payload)
            }
        }
        // Unsent work is the last word on this device, whatever a refresh managed to save before it was interrupted.
        for item in loaded.outbox.values.sorted(by: { $0.createdAt < $1.createdAt }) { Self.reapply(item, to: &loaded) }
        state = loaded
        notify()
    }

    /// Yields once immediately, then after every change.
    public func changes() -> AsyncStream<Void> {
        let key = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        listeners[key] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.removeListener(key) } }
        continuation.yield()
        return stream
    }

    private func removeListener(_ key: UUID) { listeners[key] = nil }
    private func notify() { listeners.values.forEach { $0.yield() } }

    // MARK: Reading

    private var viewer: ViewerContext {
        ViewerContext(
            userID: session.userID, spaces: Array(state.spaces.values), memberships: state.memberships,
            blockedUserIDs: state.preferences.blockedUserIDs,
            isSuspended: state.profiles[session.userID]?.isSuspended ?? false)
    }

    public func me() -> UserProfile? { state.profiles[session.userID] }
    public func profile(_ id: EntityID<UserProfile>) -> UserProfile? { state.profiles[id] }
    public func preferences() -> LocalPreferences { state.preferences }
    public func hasContent() -> Bool { !state.spaces.isEmpty }

    public func mySpaces() -> [Space] {
        let viewer = viewer
        return state.spaces.values.filter { viewer.role(in: $0.id) != nil }.sorted { $0.name < $1.name }
    }

    public func role(in spaceID: EntityID<Space>) -> Role? { viewer.role(in: spaceID) }

    public func documents(in scope: ViewerContext.Scope) -> [SearchDocument] {
        documents(for: viewer.readable(Array(state.cards.values), in: scope))
    }

    public func card(_ id: EntityID<KnowledgeCard>) -> SearchDocument? {
        guard let card = state.cards[id], viewer.canRead(card) else { return nil }
        return documents(for: [card]).first
    }

    private func documents(for cards: [KnowledgeCard]) -> [SearchDocument] {
        let confirmations = Dictionary(grouping: state.confirmations.values, by: \.cardID)
        let reviews = Dictionary(grouping: state.reviews.values, by: \.cardID)
        let comments = Dictionary(grouping: state.comments.values, by: \.cardID)
        let reports = Dictionary(grouping: state.safetyReports.values, by: \.cardID)
        return cards.map { card in
            SearchDocument(
                card: card,
                evidence: EvidenceSummary(
                    card: card, confirmations: confirmations[card.id] ?? [], reviews: reviews[card.id] ?? [],
                    comments: comments[card.id] ?? [], reports: reports[card.id] ?? []),
                authorName: state.profiles[card.authorID]?.displayName ?? "")
        }
    }

    public func canEdit(_ id: EntityID<KnowledgeCard>) -> Bool { state.cards[id].map(viewer.canEdit) ?? false }

    public func confirmations(for id: EntityID<KnowledgeCard>) -> [FieldConfirmation] {
        guard card(id) != nil else { return [] }
        return state.confirmations.values.filter { $0.cardID == id }.sorted { $0.createdAt > $1.createdAt }
    }

    public func comments(for id: EntityID<KnowledgeCard>) -> [CardComment] {
        guard card(id) != nil else { return [] }
        return state.comments.values
            .filter { $0.cardID == id && !state.preferences.blockedUserIDs.contains($0.authorID) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    public func feed(_ filter: FeedFilter) -> [FeedItem] {
        guard let me = me() else { return [] }
        return FeedBuilder.build(
            cards: documents(in: .everything).map { ($0.card, $0.evidence) }, viewer: me,
            follows: state.preferences.follows, filter: filter, now: now())
    }

    public func questions() -> [CommunityQuestion] {
        let viewer = viewer
        return state.questions.values
            .filter { viewer.role(in: $0.spaceID) != nil && !state.preferences.blockedUserIDs.contains($0.authorID) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func reputation(of userID: EntityID<UserProfile>, in trade: Trade) -> Reputation {
        // Public work only: a badge must be explainable to anyone who can see it.
        let cards = viewer.readable(Array(state.cards.values), in: .publicOnly)
        return Reputation(
            userID: userID, trade: trade, profile: state.profiles[userID], cards: cards,
            confirmations: Array(state.confirmations.values), reviews: Array(state.reviews.values),
            comments: Array(state.comments.values), reports: Array(state.safetyReports.values))
    }

    public func equipment() -> [EquipmentRecord] {
        state.equipment.values.filter { $0.ownerID == session.userID }.sorted { $0.createdAt > $1.createdAt }
    }

    public func playbooks() -> [Playbook] {
        let viewer = viewer
        return state.playbooks.values.filter { viewer.role(in: $0.spaceID) != nil }.sorted { $0.title < $1.title }
    }

    public func runs() -> [PlaybookRun] {
        state.runs.values.filter { $0.technicianID == session.userID }.sorted { $0.startedAt > $1.startedAt }
    }

    public func knownBrands() -> Set<String> {
        Set(documents(in: .everything).map(\.card.content.equipment.brand).filter { !$0.isEmpty })
    }

    public func syncStatus() -> SyncStatus {
        var status = SyncStatus()
        for item in state.outbox.values {
            if case .rejected = item.state { status.rejected.append(item) } else { status.waiting += 1 }
        }
        status.rejected.sort { $0.createdAt < $1.createdAt }
        status.conflicts = state.conflicts.values.sorted { $0.id.description < $1.id.description }
        status.lastSyncedAt = lastSyncedAt
        status.isOffline = isOffline
        return status
    }

    // MARK: Writing

    public func saveProfile(_ profile: UserProfile) async throws {
        guard profile.id == session.userID else { throw RepositoryError.notPermitted }
        try await commit(.updateProfile(profile), Self.record(.profile, profile.id, profile)) {
            $0.profiles[profile.id] = profile
        }
    }

    public func savePreferences(_ change: @Sendable (inout LocalPreferences) -> Void) async throws {
        var preferences = state.preferences
        change(&preferences)
        try await store.commit(upserts: [Self.preferencesRecord(preferences)], deletes: [])
        state.preferences = preferences
        notify()
    }

    @discardableResult
    public func confirm(
        _ cardID: EntityID<KnowledgeCard>, outcome: FieldOutcome, modelTested: String, note: String
    ) async throws -> FieldConfirmation {
        guard let card = state.cards[cardID], viewer.canRead(card) else { throw RepositoryError.notFound }
        guard viewer.can(.confirm, in: card.spaceID) else { throw RepositoryError.notPermitted }
        guard !outcome.requiresNote || !note.isBlank else { throw RepositoryError.noteRequired }
        let item = FieldConfirmation(
            cardID: cardID, revisionID: card.current.id, technicianID: session.userID, outcome: outcome,
            modelTested: modelTested.trimmed, note: note.trimmed, createdAt: now())
        try await commit(.confirm(item), Self.record(.confirmation, item.id, item)) { $0.confirmations[item.id] = item }
        return item
    }

    public func comment(on cardID: EntityID<KnowledgeCard>, kind: CardComment.Kind, text: String) async throws {
        guard let card = state.cards[cardID], viewer.canRead(card) else { throw RepositoryError.notFound }
        guard viewer.can(.comment, in: card.spaceID) else { throw RepositoryError.notPermitted }
        guard !text.isBlank else { throw RepositoryError.emptyText }
        let item = CardComment(
            cardID: cardID, revisionID: card.current.id, authorID: session.userID, kind: kind, text: text.trimmed,
            createdAt: now())
        try await commit(.comment(item), Self.record(.comment, item.id, item)) { $0.comments[item.id] = item }
    }

    public func report(_ cardID: EntityID<KnowledgeCard>, reason: ContentReport.Reason, details: String) async throws {
        guard let card = state.cards[cardID], viewer.canRead(card) else { throw RepositoryError.notFound }
        let item = ContentReport(
            cardID: cardID, revisionID: card.current.id, reporterID: session.userID, reason: reason,
            details: details.trimmed, createdAt: now())
        // An unsafe report changes the card on this device at once, before any network call.
        let isUnsafe = reason == .unsafeInstructions
        try await commit(.report(item), isUnsafe ? Self.record(.safetyReport, item.id, item) : nil) {
            if isUnsafe { $0.safetyReports[item.id] = item }
        }
    }

    public func ask(title: String, details: String, equipment: EquipmentRef, in spaceID: EntityID<Space>) async throws {
        guard viewer.can(.comment, in: spaceID) else { throw RepositoryError.notPermitted }
        guard !title.isBlank else { throw RepositoryError.emptyText }
        let item = CommunityQuestion(
            spaceID: spaceID, authorID: session.userID, title: title.trimmed, details: details.trimmed,
            equipment: equipment, createdAt: now())
        try await commit(.ask(item), Self.record(.question, item.id, item)) { $0.questions[item.id] = item }
    }

    @discardableResult
    public func createDraft(_ content: CardContent, in spaceID: EntityID<Space>) async throws -> KnowledgeCard {
        guard viewer.can(.createCard, in: spaceID) else { throw RepositoryError.notPermitted }
        let card = KnowledgeCard(authorID: session.userID, spaceID: spaceID, content: content, createdAt: now())
        try await commit(.createCard(card), Self.record(.card, card.id, card)) { $0.cards[card.id] = card }
        return card
    }

    public func edit(_ cardID: EntityID<KnowledgeCard>, content: CardContent, changeNote: String) async throws {
        guard var card = state.cards[cardID] else { throw RepositoryError.notFound }
        guard viewer.canEdit(card) else { throw RepositoryError.notPermitted }
        guard content != card.content else { return }
        let base = card.current
        let edited = card.append(content, editorID: session.userID, changeNote: changeNote, at: now())
        try await commit(.editCard(cardID, base: base, edited: edited), Self.record(.card, cardID, card)) { [card] in $0.cards[cardID] = card }
    }

    /// Returns the decision so the screen can explain what is missing or who must review.
    public func submitForPublishing(_ cardID: EntityID<KnowledgeCard>) async throws -> PublishDecision {
        guard var card = state.cards[cardID] else { throw RepositoryError.notFound }
        guard card.authorID == session.userID, viewer.can(.createCard, in: card.spaceID) else {
            return .blocked([.notPermitted])
        }
        let decision = PublishingRules.evaluate(
            card.content, isPrivateSpace: state.spaces[card.spaceID]?.isPrivate ?? false)
        switch decision {
        case .blocked: return decision
        case .needsExpertReview: card.status = .inReview
        case .publish: card.status = .published
        }
        try await commit(.submitForPublishing(cardID), Self.record(.card, cardID, card)) { [card] in $0.cards[cardID] = card }
        return decision
    }

    public func saveEquipment(_ record: EquipmentRecord) async throws {
        guard record.ownerID == session.userID else { throw RepositoryError.notPermitted }
        try await store.commit(upserts: [Self.record(.equipment, record.id, record)], deletes: [])
        state.equipment[record.id] = record
        notify()
    }

    public func deleteEquipment(_ id: EntityID<EquipmentRecord>) async throws {
        try await store.commit(upserts: [], deletes: [RecordKey(kind: .equipment, key: id.description)])
        state.equipment[id] = nil
        notify()
    }

    public func saveRun(_ run: PlaybookRun) async throws {
        guard run.technicianID == session.userID else { throw RepositoryError.notPermitted }
        try await store.commit(upserts: [Self.record(.playbookRun, run.id, run)], deletes: [])
        state.runs[run.id] = run
        notify()
    }

    private func commit(
        _ operation: SyncOperation, _ record: StoredRecord?, _ apply: (inout State) -> Void
    ) async throws {
        // Outbox order must match the order the user worked in, even within one clock tick.
        let latest = state.outbox.values.map(\.createdAt).max() ?? .distantPast
        let item = OutboxItem(operation: operation, createdAt: max(now(), latest.addingTimeInterval(0.001)))
        try await store.commit(
            upserts: [Self.record(.outbox, item.id, item)] + (record.map { [$0] } ?? []), deletes: [])
        state.outbox[item.id] = item
        apply(&state)
        notify()
    }

    // MARK: Sync

    /// Sends waiting work in order, then refreshes. Safe to call at any time.
    public func sync() async {
        guard !isClosed else { return }
        if let runningSync {
            syncRequestedDuringSync = true
            return await runningSync.value
        }
        let task = Task { await runSync() }
        runningSync = task
        await task.value
    }

    private func runSync() async {
        repeat {
            syncRequestedDuringSync = false
            do {
                try await push()
                try await pull()
                isOffline = false
                lastSyncedAt = now()
            } catch {
                isOffline = true
                syncRequestedDuringSync = false
            }
        } while syncRequestedDuringSync && !isClosed
        runningSync = nil
        notify()
    }

    private func push() async throws {
        while !isClosed, let item = state.outbox.values.filter({ $0.state == .waiting }).min(by: { $0.createdAt < $1.createdAt }) {
            do {
                try await server.apply(item, session: session)
                try await finish(item)
            } catch SyncError.staleRevision(let serverCard) {
                try await reconcile(item, with: serverCard)
            } catch SyncError.rejected(let reason) {
                try await reject(item, reason)
            } catch {
                state.outbox[item.id]?.attempts += 1
                throw error
            }
        }
    }

    private func finish(_ item: OutboxItem) async throws {
        try await store.commit(upserts: [], deletes: [RecordKey(kind: .outbox, key: item.id.description)])
        state.outbox[item.id] = nil
    }

    private func reject(_ item: OutboxItem, _ reason: SyncRejection) async throws {
        var rejected = item
        rejected.attempts += 1
        rejected.state = .rejected(reason)
        try await store.commit(upserts: [Self.record(.outbox, item.id, rejected)], deletes: [])
        state.outbox[item.id] = rejected
    }

    private func reconcile(_ item: OutboxItem, with serverCard: KnowledgeCard) async throws {
        guard case .editCard(let cardID, let base, let mine) = item.operation else { return try await reject(item, .invalid) }
        let theirs = serverCard.current
        let (merged, fields) = ThreeWayMerge.merge(base: base.content, mine: mine.content, theirs: theirs.content)
        let outboxKey = RecordKey(kind: .outbox, key: item.id.description)
        if fields.isEmpty {
            // A new item and revision, because what is sent is no longer what was first queued.
            let edited = CardRevision(
                number: theirs.number + 1, content: merged, editorID: mine.editorID, changeNote: mine.changeNote,
                createdAt: mine.createdAt)
            let retry = OutboxItem(operation: .editCard(cardID, base: theirs, edited: edited), createdAt: item.createdAt)
            try await store.commit(upserts: [Self.record(.outbox, retry.id, retry)], deletes: [outboxKey])
            state.outbox[item.id] = nil
            state.outbox[retry.id] = retry
        } else {
            let conflict = MergeConflict(id: EntityID(), cardID: cardID, mine: mine, theirs: theirs, merged: merged, fields: fields)
            try await store.commit(
                upserts: [Self.record(.conflict, conflict.id, conflict), Self.record(.card, cardID, serverCard)],
                deletes: [outboxKey])
            state.outbox[item.id] = nil
            state.conflicts[conflict.id] = conflict
            state.cards[cardID] = serverCard
        }
    }

    public func resolve(_ conflictID: EntityID<MergeConflict>, keepingMine fields: Set<CardField>) async throws {
        guard let conflict = state.conflicts[conflictID] else { throw RepositoryError.notFound }
        let content = conflict.resolved(keepingMine: fields)
        if var card = state.cards[conflict.cardID], content != conflict.theirs.content {
            // Based on what the user compared against, so an even newer change is caught again.
            let edited = card.append(
                content, editorID: session.userID, changeNote: conflict.mine.changeNote, at: now())
            let operation = SyncOperation.editCard(card.id, base: conflict.theirs, edited: edited)
            try await commit(operation, Self.record(.card, card.id, card)) { [card] in $0.cards[card.id] = card }
        }
        try await store.commit(upserts: [], deletes: [RecordKey(kind: .conflict, key: conflictID.description)])
        state.conflicts[conflictID] = nil
        notify()
    }

    /// Removes a refused item after the user has seen it.
    public func discardRejected(_ id: EntityID<OutboxItem>) async throws {
        guard let item = state.outbox[id], case .rejected = item.state else { throw RepositoryError.notFound }
        try await finish(item)
        notify()
    }

    private func pull() async throws {
        let remote = try await server.fetch(for: session)
        guard !isClosed else { return }
        // No suspension between here and `state = next`, so nothing the user saves can be lost in between.
        var next = state
        next.profiles = Self.index(remote.profiles)
        next.spaces = Self.index(remote.spaces)
        next.memberships = remote.memberships
        next.cards = Self.index(remote.cards)
        next.confirmations = Self.index(remote.confirmations)
        next.reviews = Self.index(remote.reviews)
        next.comments = Self.index(remote.comments)
        next.questions = Self.index(remote.questions)
        next.playbooks = Self.index(remote.playbooks)
        next.safetyReports = Self.index(remote.safetyReports)
        // Anything unsent, waiting or refused, stays visible on top of the server's copy.
        for item in state.outbox.values.sorted(by: { $0.createdAt < $1.createdAt }) { Self.reapply(item, to: &next) }
        state = next

        let upserts = sharedRecords(next)
        let kept = Set(upserts.map { RecordKey(kind: $0.kind, key: $0.key) })
        let stale = try await store.loadAll()
            .filter { !$0.kind.isLocalOnly }
            .map { RecordKey(kind: $0.kind, key: $0.key) }
            .filter { !kept.contains($0) }
        try await store.commit(upserts: upserts, deletes: stale)
    }

    private static func reapply(_ item: OutboxItem, to state: inout State) {
        switch item.operation {
        case .createCard(let card):
            if state.cards[card.id] == nil { state.cards[card.id] = card }
        case .editCard(let id, let base, let edited):
            guard var card = state.cards[id], card.current.id == base.id else { return }
            card.append(
                edited.content, editorID: edited.editorID, changeNote: edited.changeNote, at: edited.createdAt, id: edited.id)
            state.cards[id] = card
        case .submitForPublishing(let id):
            guard let card = state.cards[id], card.status == .draft, item.state == .waiting else { return }
            switch PublishingRules.evaluate(card.content, isPrivateSpace: state.spaces[card.spaceID]?.isPrivate ?? false) {
            case .blocked: break
            case .needsExpertReview: state.cards[id]?.status = .inReview
            case .publish: state.cards[id]?.status = .published
            }
        case .confirm(let value): state.confirmations[value.id] = value
        case .comment(let value): state.comments[value.id] = value
        case .report(let value):
            if value.reason == .unsafeInstructions { state.safetyReports[value.id] = value }
        case .ask(let value): state.questions[value.id] = value
        case .updateProfile(var value):
            if let server = state.profiles[value.id] { value.keepServerControlledFields(of: server) }
            state.profiles[value.id] = value
        }
    }

    // MARK: Export and deletion

    /// Everything the user made or privately recorded, as readable JSON.
    public func exportData() throws -> Data {
        struct Export: Encodable {
            let exportedAt: Date
            let profile: UserProfile?
            let cards: [KnowledgeCard]
            let fieldReports: [FieldConfirmation]
            let comments: [CardComment]
            let questions: [CommunityQuestion]
            let equipment: [EquipmentRecord]
            let playbookRuns: [PlaybookRun]
            let preferences: LocalPreferences
            let unsentWork: [OutboxItem]
        }
        let me = session.userID
        return try Coding.encodeReadable(Export(
            exportedAt: now(), profile: state.profiles[me], cards: state.cards.values.filter { $0.authorID == me },
            fieldReports: state.confirmations.values.filter { $0.technicianID == me },
            comments: state.comments.values.filter { $0.authorID == me },
            questions: state.questions.values.filter { $0.authorID == me }, equipment: equipment(), playbookRuns: runs(),
            preferences: state.preferences, unsentWork: Array(state.outbox.values)))
    }

    /// Closes the repository for good. A refresh still in flight must finish first, or it could write data back.
    public func eraseLocalData() async throws {
        isClosed = true
        runningSync?.cancel()
        await runningSync?.value
        try await store.eraseEverything()
        state = State()
        lastSyncedAt = nil
        notify()
    }

    // MARK: Records

    private static func insert<Value: Codable & Identifiable>(
        _ record: StoredRecord, into table: inout [Value.ID: Value]
    ) throws {
        let value: Value = try Coding.decode(record.payload)
        table[value.id] = value
    }

    private static func index<Value: Identifiable>(_ values: [Value]) -> [Value.ID: Value] {
        Dictionary(values.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
    }

    private static func record<Value: Encodable>(
        _ kind: StoredRecord.Kind, _ key: some CustomStringConvertible, _ value: Value
    ) -> StoredRecord {
        StoredRecord(kind: kind, key: key.description, payload: Coding.encode(value))
    }

    private static func preferencesRecord(_ value: LocalPreferences) -> StoredRecord {
        StoredRecord(kind: .preferences, key: "me", payload: Coding.encode(value))
    }

    private func sharedRecords(_ state: State) -> [StoredRecord] {
        func all<Value: Encodable & Identifiable>(_ kind: StoredRecord.Kind, _ table: [Value.ID: Value]) -> [StoredRecord]
        where Value.ID: CustomStringConvertible {
            table.map { Self.record(kind, $0.key, $0.value) }
        }
        return all(.profile, state.profiles) + all(.space, state.spaces)
            + state.memberships.map { Self.record(.membership, "\($0.userID)/\($0.spaceID)", $0) }
            + all(.card, state.cards) + all(.confirmation, state.confirmations) + all(.review, state.reviews)
            + all(.comment, state.comments) + all(.question, state.questions) + all(.playbook, state.playbooks)
            + all(.safetyReport, state.safetyReports)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
