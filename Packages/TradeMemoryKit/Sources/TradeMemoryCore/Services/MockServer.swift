import Foundation

/// An in-memory stand-in for the real API. It enforces the same rules the real server must,
/// so a client bug cannot pass unnoticed during development.
public actor MockServer: KnowledgeServer {
    private struct Saved: Codable {
        var data: RemoteSnapshot
        var allReports: [ContentReport]
        var applied: Set<EntityID<OutboxItem>>
    }

    private var data: RemoteSnapshot
    private var allReports: [ContentReport] = []
    private var applied: Set<EntityID<OutboxItem>> = []
    private let file: URL?
    private var auditLog: [AuditEvent] = []
    private var isReachable = true
    private var dropNextResponse = false
    private let now: @Sendable () -> Date

    /// Pass a file to keep the pretend server's state between launches, as a real server would.
    public init(data: RemoteSnapshot, file: URL? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.file = file
        self.now = now
        if let file, let bytes = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: bytes) {
            self.data = saved.data
            allReports = saved.allReports
            applied = saved.applied
        } else {
            self.data = data
        }
    }

    private func save() throws {
        guard let file else { return }
        try JSONEncoder().encode(Saved(data: data, allReports: allReports, applied: applied)).write(to: file, options: .atomic)
    }

    // MARK: Test controls

    public func setReachable(_ value: Bool) { isReachable = value }
    /// Applies the next write but loses the reply, as a dropped connection would.
    public func loseNextResponse() { dropNextResponse = true }
    public func cards() -> [KnowledgeCard] { data.cards }
    public func confirmations() -> [FieldConfirmation] { data.confirmations }
    public func audit() -> [AuditEvent] { auditLog }
    public func suspend(_ id: EntityID<UserProfile>) {
        guard let index = data.profiles.firstIndex(where: { $0.id == id }) else { return }
        data.profiles[index].suspendedAt = now()
    }

    // MARK: KnowledgeServer

    public func fetch(for session: Session) throws -> RemoteSnapshot {
        guard isReachable else { throw SyncError.offline }
        let viewer = viewer(for: session)
        var result = RemoteSnapshot()
        result.spaces = data.spaces.filter { viewer.role(in: $0.id) != nil }
        let spaceIDs = Set(result.spaces.map(\.id))
        result.memberships = data.memberships.filter { spaceIDs.contains($0.spaceID) }
        result.cards = data.cards.filter(viewer.canRead)
        let cardIDs = Set(result.cards.map(\.id))
        result.confirmations = data.confirmations.filter { cardIDs.contains($0.cardID) }
        result.reviews = data.reviews.filter { cardIDs.contains($0.cardID) }
        result.comments = data.comments.filter { cardIDs.contains($0.cardID) }
        result.questions = data.questions.filter { spaceIDs.contains($0.spaceID) }
        result.playbooks = data.playbooks.filter { spaceIDs.contains($0.spaceID) }
        // The reporter's identity and words go to moderators only.
        result.safetyReports = allReports
            .filter { $0.reason == .unsafeInstructions && cardIDs.contains($0.cardID) }
            .map {
                ContentReport(
                    id: $0.id, cardID: $0.cardID, revisionID: $0.revisionID, reporterID: EntityID(), reason: $0.reason, details: "",
                    createdAt: $0.createdAt)
            }
        // People are visible through public work or a shared private space.
        let sharedPrivate = Set(result.spaces.filter(\.isPrivate).map(\.id))
        let colleagues = Set(data.memberships.filter { sharedPrivate.contains($0.spaceID) }.map(\.userID))
        let contributors = Set(
            result.cards.map(\.authorID) + result.confirmations.map(\.technicianID) + result.comments.map(\.authorID)
                + result.reviews.map(\.reviewerID) + result.questions.map(\.authorID))
        result.profiles = data.profiles.filter {
            $0.id == session.userID || colleagues.contains($0.id) || contributors.contains($0.id)
        }
        return result
    }

    public func apply(_ item: OutboxItem, session: Session) throws {
        guard isReachable else { throw SyncError.offline }
        if !applied.contains(item.id) {
            try perform(item.operation, session: session)
            applied.insert(item.id)
            try save()
        }
        if dropNextResponse {
            dropNextResponse = false
            throw SyncError.offline
        }
    }

    private func perform(_ operation: SyncOperation, session: Session) throws {
        let user = session.userID
        let viewer = viewer(for: session)
        switch operation {
        case .createCard(let card):
            guard card.authorID == user, card.status == .draft, viewer.can(.createCard, in: card.spaceID) else { throw denied }
            guard !data.cards.contains(where: { $0.id == card.id }) else { throw SyncError.rejected(.invalid) }
            data.cards.append(card)
        case .editCard(let id, let base, let edited):
            let index = try readableCardIndex(id, viewer)
            guard edited.editorID == user, viewer.canEdit(data.cards[index]) else { throw denied }
            guard data.cards[index].current.id == base.id else { throw SyncError.staleRevision(data.cards[index]) }
            data.cards[index].append(
                edited.content, editorID: user, changeNote: edited.changeNote, at: now(), id: edited.id)
            log(user, .cardEdited, id)
            // An edit must not slip past the checks that applied when the card was first published.
            if data.cards[index].status == .published { try publish(index, user) }
        case .submitForPublishing(let id):
            let index = try readableCardIndex(id, viewer)
            guard data.cards[index].authorID == user, viewer.can(.createCard, in: data.cards[index].spaceID) else { throw denied }
            try publish(index, user)
        case .confirm(let value):
            let index = try readableCardIndex(value.cardID, viewer)
            guard value.technicianID == user, viewer.can(.confirm, in: data.cards[index].spaceID) else { throw denied }
            guard !value.outcome.requiresNote || !value.note.isBlank else { throw SyncError.rejected(.invalid) }
            data.confirmations.append(value)
            if value.outcome == .unsafeOrInaccurate { log(user, .safetyReported, value.cardID) }
        case .comment(let value):
            let index = try readableCardIndex(value.cardID, viewer)
            guard value.authorID == user, value.acceptedAt == nil,
                  viewer.can(.comment, in: data.cards[index].spaceID) else { throw denied }
            data.comments.append(value)
        case .report(let value):
            _ = try readableCardIndex(value.cardID, viewer)
            guard value.reporterID == user else { throw denied }
            allReports.append(value)
            log(user, value.reason == .unsafeInstructions ? .safetyReported : .contentReported, value.cardID)
        case .ask(let value):
            guard value.authorID == user, viewer.can(.comment, in: value.spaceID) else { throw denied }
            data.questions.append(value)
        case .updateProfile(var value):
            guard value.id == user else { throw denied }
            if let index = data.profiles.firstIndex(where: { $0.id == user }) {
                value.keepServerControlledFields(of: data.profiles[index])
                data.profiles[index] = value
            } else {
                var blank = value
                blank.suspendedAt = nil
                blank.qualifications = []
                value.keepServerControlledFields(of: blank)
                data.profiles.append(value)
            }
        }
    }

    private func publish(_ index: Int, _ user: EntityID<UserProfile>) throws {
        let card = data.cards[index]
        let isPrivate = data.spaces.first { $0.id == card.spaceID }?.isPrivate ?? false
        switch PublishingRules.evaluate(card.content, isPrivateSpace: isPrivate) {
        case .blocked:
            // A published card that no longer passes goes back to review; a draft is refused.
            guard card.status == .published else { throw SyncError.rejected(.invalid) }
            data.cards[index].status = .inReview
        case .needsExpertReview: data.cards[index].status = .inReview
        case .publish:
            guard card.status != .published else { return }
            data.cards[index].status = .published
            log(user, .cardPublished, card.id)
        }
    }

    private var denied: SyncError { .rejected(.notPermitted) }

    /// "Not found" for both missing and unreadable cards, so an outsider learns nothing.
    private func readableCardIndex(_ id: EntityID<KnowledgeCard>, _ viewer: ViewerContext) throws -> Int {
        guard let index = data.cards.firstIndex(where: { $0.id == id }), viewer.canRead(data.cards[index]) else {
            throw SyncError.rejected(.notFound)
        }
        return index
    }

    private func viewer(for session: Session) -> ViewerContext {
        ViewerContext(
            userID: session.userID, spaces: data.spaces, memberships: data.memberships,
            isSuspended: data.profiles.first { $0.id == session.userID }?.isSuspended ?? false)
    }

    private func log(_ actor: EntityID<UserProfile>, _ action: AuditEvent.Action, _ card: EntityID<KnowledgeCard>) {
        auditLog.append(AuditEvent(actorID: actor, action: action, targetID: card.description, createdAt: now()))
    }
}

/// Accepts the fixed development code. It must never be compiled into a release build.
public struct MockAuthService: AuthService {
    public static let developmentCode = "000000"
    private let userID: EntityID<UserProfile>

    public init(userID: EntityID<UserProfile>) { self.userID = userID }

    public func requestEmailCode(for email: String) async throws {
        guard email.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) != nil else { throw AuthError.invalidEmail }
    }

    public func signIn(_ method: SignInMethod) async throws -> Session {
        if case .emailCode(_, let code) = method, code != Self.developmentCode { throw AuthError.invalidCode }
        return Session(userID: userID, token: UUID().uuidString)
    }

    public func signOut(_ session: Session) async {}
    public func deleteAccount(_ session: Session) async throws {}
}
