import Foundation

public struct EquipmentRef: Codable, Sendable, Hashable {
    public var brand: String
    public var model: String
    public var category: String

    public init(brand: String, model: String, category: String) {
        self.brand = brand
        self.model = model
        self.category = category
    }
}

public struct Part: Codable, Sendable, Hashable {
    public var name: String
    public var partNumber: String?
    public init(name: String, partNumber: String? = nil) {
        self.name = name
        self.partNumber = partNumber
    }
}

public struct SafetyWarning: Codable, Sendable, Hashable {
    public var hazard: Hazard
    public var text: String
    public init(hazard: Hazard, text: String) {
        self.hazard = hazard
        self.text = text
    }
}

public struct RegionalNote: Codable, Sendable, Hashable {
    public var regionCode: String
    public var text: String
    public var sourceURL: URL?
    public init(regionCode: String, text: String, sourceURL: URL? = nil) {
        self.regionCode = regionCode
        self.text = text
        self.sourceURL = sourceURL
    }
}

public struct DocumentLink: Codable, Sendable, Hashable {
    public var title: String
    public var url: URL
    public init(title: String, url: URL) {
        self.title = title
        self.url = url
    }
}

public struct MediaRef: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable { case photo, video, voice }
    public let id: EntityID<MediaRef>
    public var kind: Kind
    /// File name inside the app's protected media directory. Never an absolute path.
    public var fileName: String
    public var caption: String

    public init(id: EntityID<MediaRef> = EntityID(), kind: Kind, fileName: String, caption: String = "") {
        self.id = id
        self.kind = kind
        self.fileName = fileName
        self.caption = caption
    }
}

public struct FailedAttempt: Codable, Sendable, Hashable, Identifiable {
    public let id: EntityID<FailedAttempt>
    public var tried: String
    public var whyItFailed: String
    public var misleadingSymptom: String
    public var whatWorked: String
    public var avoid: String

    public init(
        id: EntityID<FailedAttempt> = EntityID(), tried: String, whyItFailed: String = "",
        misleadingSymptom: String = "", whatWorked: String = "", avoid: String = ""
    ) {
        self.id = id
        self.tried = tried
        self.whyItFailed = whyItFailed
        self.misleadingSymptom = misleadingSymptom
        self.whatWorked = whatWorked
        self.avoid = avoid
    }
}

/// Everything a technician can edit. Each saved edit becomes a new immutable `CardRevision`.
public struct CardContent: Codable, Sendable, Hashable {
    public var title: String
    public var problem: String
    public var trade: Trade
    public var equipment: EquipmentRef
    public var errorCode: String
    public var symptoms: [String]
    public var diagnosticSteps: [String]
    public var solution: [String]
    public var parts: [Part]
    public var tools: [String]
    public var estimatedMinutes: Int?
    public var warnings: [SafetyWarning]
    public var documents: [DocumentLink]
    public var regionalNotes: [RegionalNote]
    public var failedAttempts: [FailedAttempt]
    public var media: [MediaRef]
    public var tags: [String]

    public init(
        title: String = "", problem: String = "", trade: Trade = .applianceRepair,
        equipment: EquipmentRef = EquipmentRef(brand: "", model: "", category: ""), errorCode: String = "",
        symptoms: [String] = [], diagnosticSteps: [String] = [], solution: [String] = [], parts: [Part] = [],
        tools: [String] = [], estimatedMinutes: Int? = nil, warnings: [SafetyWarning] = [],
        documents: [DocumentLink] = [], regionalNotes: [RegionalNote] = [], failedAttempts: [FailedAttempt] = [],
        media: [MediaRef] = [], tags: [String] = []
    ) {
        self.title = title
        self.problem = problem
        self.trade = trade
        self.equipment = equipment
        self.errorCode = errorCode
        self.symptoms = symptoms
        self.diagnosticSteps = diagnosticSteps
        self.solution = solution
        self.parts = parts
        self.tools = tools
        self.estimatedMinutes = estimatedMinutes
        self.warnings = warnings
        self.documents = documents
        self.regionalNotes = regionalNotes
        self.failedAttempts = failedAttempts
        self.media = media
        self.tags = tags
    }
}

public struct CardRevision: Codable, Sendable, Hashable, Identifiable {
    /// Chosen by the device that wrote it. Numbers can shift when two people edit offline; this never does.
    public let id: EntityID<CardRevision>
    public let number: Int
    public let content: CardContent
    public let editorID: EntityID<UserProfile>
    public let changeNote: String
    public let createdAt: Date

    public init(
        id: EntityID<CardRevision> = EntityID(), number: Int, content: CardContent, editorID: EntityID<UserProfile>, changeNote: String,
        createdAt: Date
    ) {
        self.id = id
        self.number = number
        self.content = content
        self.editorID = editorID
        self.changeNote = changeNote
        self.createdAt = createdAt
    }
}

public struct KnowledgeCard: Codable, Sendable, Hashable, Identifiable {
    public enum Status: String, Codable, Sendable { case draft, inReview, published, removed }

    public let id: EntityID<KnowledgeCard>
    public let authorID: EntityID<UserProfile>
    public let spaceID: EntityID<Space>
    public var status: Status
    public private(set) var revisions: [CardRevision]
    public var lastReviewedAt: Date?

    /// A card always starts with one revision, so `current` can never be missing.
    public init(
        id: EntityID<KnowledgeCard> = EntityID(), authorID: EntityID<UserProfile>, spaceID: EntityID<Space>, status: Status = .draft,
        content: CardContent, createdAt: Date, lastReviewedAt: Date? = nil
    ) {
        self.id = id
        self.authorID = authorID
        self.spaceID = spaceID
        self.status = status
        self.lastReviewedAt = lastReviewedAt
        revisions = [CardRevision(number: 1, content: content, editorID: authorID, changeNote: "", createdAt: createdAt)]
    }

    private enum CodingKeys: String, CodingKey {
        case id, authorID, spaceID, status, revisions, lastReviewedAt
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(EntityID<KnowledgeCard>.self, forKey: .id)
        authorID = try values.decode(EntityID<UserProfile>.self, forKey: .authorID)
        spaceID = try values.decode(EntityID<Space>.self, forKey: .spaceID)
        status = try values.decode(Status.self, forKey: .status)
        lastReviewedAt = try values.decodeIfPresent(Date.self, forKey: .lastReviewedAt)
        revisions = try values.decode([CardRevision].self, forKey: .revisions)
        guard !revisions.isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: .revisions, in: values, debugDescription: "A card must have at least one revision")
        }
    }

    public var current: CardRevision { revisions[revisions.count - 1] }
    public var content: CardContent { current.content }
    public var createdAt: Date { revisions[0].createdAt }
    public var updatedAt: Date { current.createdAt }

    public func revision(_ id: EntityID<CardRevision>) -> CardRevision? { revisions.first { $0.id == id } }

    /// Versions a technician following the current procedure would recognise as the same work.
    /// Fixing a typo in the title keeps earlier field reports; changing a step or a warning does not.
    public var revisionsWithCurrentProcedure: Set<EntityID<CardRevision>> {
        Set(revisions.filter { $0.content.hasSameProcedure(as: content) }.map(\.id))
    }

    @discardableResult
    public mutating func append(
        _ content: CardContent, editorID: EntityID<UserProfile>, changeNote: String, at date: Date,
        id: EntityID<CardRevision> = EntityID()
    ) -> CardRevision {
        let revision = CardRevision(
            id: id, number: current.number + 1, content: content, editorID: editorID, changeNote: changeNote, createdAt: date)
        revisions.append(revision)
        return revision
    }
}

extension CardContent {
    func hasSameProcedure(as other: CardContent) -> Bool {
        equipment == other.equipment && errorCode == other.errorCode && diagnosticSteps == other.diagnosticSteps
            && solution == other.solution && parts == other.parts && warnings == other.warnings
    }
}
