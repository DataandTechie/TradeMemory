import Foundation

public enum FieldOutcome: String, Codable, Sendable, CaseIterable, Identifiable {
    case workedExactly, workedWithModification, didNotWork, unsafeOrInaccurate, needsMoreInformation
    public var id: Self { self }
    public var isSuccess: Bool { self == .workedExactly || self == .workedWithModification }

    /// Outcomes that are only useful to the next technician with an explanation.
    public var requiresNote: Bool { self != .workedExactly }
}

/// One technician's report from a real job. Append-only: a later report supersedes, never edits.
public struct FieldConfirmation: Codable, Sendable, Hashable, Identifiable {
    public let id: EntityID<FieldConfirmation>
    public let cardID: EntityID<KnowledgeCard>
    public let revisionID: EntityID<CardRevision>
    public let technicianID: EntityID<UserProfile>
    public let outcome: FieldOutcome
    public let modelTested: String
    public let note: String
    public let createdAt: Date

    public init(
        id: EntityID<FieldConfirmation> = EntityID(), cardID: EntityID<KnowledgeCard>, revisionID: EntityID<CardRevision>,
        technicianID: EntityID<UserProfile>, outcome: FieldOutcome, modelTested: String, note: String = "", createdAt: Date
    ) {
        self.id = id
        self.cardID = cardID
        self.revisionID = revisionID
        self.technicianID = technicianID
        self.outcome = outcome
        self.modelTested = modelTested
        self.note = note
        self.createdAt = createdAt
    }
}

/// An expert's review applies only to the revision they read.
public struct ExpertReview: Codable, Sendable, Hashable, Identifiable {
    public enum Outcome: String, Codable, Sendable { case approved, changesRequested, clearedSafetyReport }
    public let id: EntityID<ExpertReview>
    public let cardID: EntityID<KnowledgeCard>
    public let revisionID: EntityID<CardRevision>
    public let reviewerID: EntityID<UserProfile>
    public let outcome: Outcome
    public let note: String
    public let createdAt: Date

    public init(
        id: EntityID<ExpertReview> = EntityID(), cardID: EntityID<KnowledgeCard>, revisionID: EntityID<CardRevision>, reviewerID: EntityID<UserProfile>,
        outcome: Outcome, note: String = "", createdAt: Date
    ) {
        self.id = id
        self.cardID = cardID
        self.revisionID = revisionID
        self.reviewerID = reviewerID
        self.outcome = outcome
        self.note = note
        self.createdAt = createdAt
    }
}

public struct CardComment: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case comment, correction, question }
    public let id: EntityID<CardComment>
    public let cardID: EntityID<KnowledgeCard>
    public let revisionID: EntityID<CardRevision>
    public let authorID: EntityID<UserProfile>
    public let kind: Kind
    public let text: String
    public let createdAt: Date
    /// Set when the card's author or an expert accepts a correction.
    public var acceptedAt: Date?

    public init(
        id: EntityID<CardComment> = EntityID(), cardID: EntityID<KnowledgeCard>, revisionID: EntityID<CardRevision>, authorID: EntityID<UserProfile>,
        kind: Kind, text: String, createdAt: Date, acceptedAt: Date? = nil
    ) {
        self.id = id
        self.cardID = cardID
        self.revisionID = revisionID
        self.authorID = authorID
        self.kind = kind
        self.text = text
        self.createdAt = createdAt
        self.acceptedAt = acceptedAt
    }
}

public struct CommunityQuestion: Codable, Sendable, Hashable, Identifiable {
    public let id: EntityID<CommunityQuestion>
    public let spaceID: EntityID<Space>
    public let authorID: EntityID<UserProfile>
    public var title: String
    public var details: String
    public var equipment: EquipmentRef
    public var resolvedByCardID: EntityID<KnowledgeCard>?
    public let createdAt: Date

    public init(
        id: EntityID<CommunityQuestion> = EntityID(), spaceID: EntityID<Space>, authorID: EntityID<UserProfile>, title: String,
        details: String, equipment: EquipmentRef, resolvedByCardID: EntityID<KnowledgeCard>? = nil, createdAt: Date
    ) {
        self.id = id
        self.spaceID = spaceID
        self.authorID = authorID
        self.title = title
        self.details = details
        self.equipment = equipment
        self.resolvedByCardID = resolvedByCardID
        self.createdAt = createdAt
    }
}

public struct ContentReport: Codable, Sendable, Hashable, Identifiable {
    public enum Reason: String, Codable, Sendable, CaseIterable, Identifiable {
        case unsafeInstructions, inaccurate, privateInformation, copyright, harassment, spam
        public var id: Self { self }
    }
    public let id: EntityID<ContentReport>
    public let cardID: EntityID<KnowledgeCard>
    public let revisionID: EntityID<CardRevision>
    public let reporterID: EntityID<UserProfile>
    public let reason: Reason
    public let details: String
    public let createdAt: Date

    public init(
        id: EntityID<ContentReport> = EntityID(), cardID: EntityID<KnowledgeCard>, revisionID: EntityID<CardRevision>, reporterID: EntityID<UserProfile>,
        reason: Reason, details: String, createdAt: Date
    ) {
        self.id = id
        self.cardID = cardID
        self.revisionID = revisionID
        self.reporterID = reporterID
        self.reason = reason
        self.details = details
        self.createdAt = createdAt
    }
}

public struct AuditEvent: Codable, Sendable, Hashable, Identifiable {
    public enum Action: String, Codable, Sendable {
        case cardPublished, cardEdited, cardRemoved, expertReviewed, safetyReported, contentReported
        case memberRoleChanged, accountSuspended
    }
    public let id: EntityID<AuditEvent>
    public let actorID: EntityID<UserProfile>
    public let action: Action
    public let targetID: String
    public let createdAt: Date

    public init(
        id: EntityID<AuditEvent> = EntityID(), actorID: EntityID<UserProfile>, action: Action, targetID: String, createdAt: Date
    ) {
        self.id = id
        self.actorID = actorID
        self.action = action
        self.targetID = targetID
        self.createdAt = createdAt
    }
}
