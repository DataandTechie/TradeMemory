import Foundation

public enum SpaceAction: String, Sendable, CaseIterable {
    case read, comment, confirm, createCard, editOthersCard, reviewCard, publishPublicly
    case approvePlaybookRun, authorPlaybook, manageMembers, removeContent, deleteSpace
}

public enum PermissionPolicy {
    public static func allows(_ role: Role, _ action: SpaceAction) -> Bool {
        switch action {
        case .read: true
        case .comment, .confirm, .createCard: role != .viewer
        case .editOthersCard, .reviewCard, .approvePlaybookRun, .authorPlaybook:
            [.owner, .admin, .expert].contains(role)
        case .publishPublicly, .manageMembers, .removeContent: [.owner, .admin].contains(role)
        case .deleteSpace: role == .owner
        }
    }
}

/// Who is asking, and what they belong to. Every read of a card goes through this type.
public struct ViewerContext: Sendable {
    public enum Scope: Sendable, Hashable {
        /// Public communities only. Used for public search and for any AI answer shown there.
        case publicOnly
        case space(EntityID<Space>)
        /// Everything the viewer may open.
        case everything
    }

    public let userID: EntityID<UserProfile>
    private let spaces: [EntityID<Space>: Space]
    private let roles: [EntityID<Space>: Role]
    private let blockedUserIDs: Set<EntityID<UserProfile>>
    private let isSuspended: Bool

    public init(
        userID: EntityID<UserProfile>, spaces: [Space], memberships: [Membership],
        blockedUserIDs: Set<EntityID<UserProfile>> = [], isSuspended: Bool = false
    ) {
        self.userID = userID
        self.spaces = Dictionary(spaces.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        self.roles = Dictionary(
            memberships.filter { $0.userID == userID }.map { ($0.spaceID, $0.role) }, uniquingKeysWith: { _, new in new })
        self.blockedUserIDs = blockedUserIDs
        self.isSuspended = isSuspended
    }

    /// Everyone may take part in a public community. Private spaces need a membership.
    public func role(in spaceID: EntityID<Space>) -> Role? {
        guard let space = spaces[spaceID] else { return nil }
        return roles[spaceID] ?? (space.isPrivate ? nil : .technician)
    }

    public func can(_ action: SpaceAction, in spaceID: EntityID<Space>) -> Bool {
        guard let role = role(in: spaceID) else { return false }
        if isSuspended && action != .read { return false }
        return PermissionPolicy.allows(role, action)
    }

    public func canRead(_ card: KnowledgeCard) -> Bool {
        guard role(in: card.spaceID) != nil else { return false }
        guard !blockedUserIDs.contains(card.authorID) else { return false }
        switch card.status {
        case .published: return true
        case .draft: return card.authorID == userID
        case .inReview: return card.authorID == userID || can(.reviewCard, in: card.spaceID)
        case .removed: return false
        }
    }

    public func canEdit(_ card: KnowledgeCard) -> Bool {
        guard canRead(card) else { return false }
        return card.authorID == userID
            ? can(.createCard, in: card.spaceID) : can(.editOthersCard, in: card.spaceID)
    }

    public func readable(_ cards: [KnowledgeCard], in scope: Scope) -> [KnowledgeCard] {
        cards.filter { card in
            guard canRead(card) else { return false }
            switch scope {
            case .publicOnly: return spaces[card.spaceID]?.isPrivate == false
            case .space(let id): return card.spaceID == id
            case .everything: return true
            }
        }
    }
}
