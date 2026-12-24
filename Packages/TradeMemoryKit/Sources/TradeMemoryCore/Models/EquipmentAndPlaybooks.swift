import Foundation

/// A machine the technician has worked on. Visible only to its owner, because serial numbers can identify a customer.
public struct EquipmentRecord: Codable, Sendable, Hashable, Identifiable {
    public struct Repair: Codable, Sendable, Hashable, Identifiable {
        public let id: EntityID<Repair>
        public var date: Date
        public var summary: String
        public var cardID: EntityID<KnowledgeCard>?
        public init(id: EntityID<Repair> = EntityID(), date: Date, summary: String, cardID: EntityID<KnowledgeCard>? = nil) {
            self.id = id
            self.date = date
            self.summary = summary
            self.cardID = cardID
        }
    }

    public let id: EntityID<EquipmentRecord>
    public let ownerID: EntityID<UserProfile>
    public var equipment: EquipmentRef
    public var serialNumber: String
    public var nickname: String
    public var repairs: [Repair]
    public var createdAt: Date

    public init(
        id: EntityID<EquipmentRecord> = EntityID(), ownerID: EntityID<UserProfile>, equipment: EquipmentRef, serialNumber: String = "",
        nickname: String = "", repairs: [Repair] = [], createdAt: Date
    ) {
        self.id = id
        self.ownerID = ownerID
        self.equipment = equipment
        self.serialNumber = serialNumber
        self.nickname = nickname
        self.repairs = repairs
        self.createdAt = createdAt
    }
}

public struct Playbook: Codable, Sendable, Hashable, Identifiable {
    public struct Step: Codable, Sendable, Hashable, Identifiable {
        public let id: EntityID<Step>
        public var title: String
        public var instructions: String
        public var requiresPhoto: Bool
        public var isCheckpoint: Bool
        public init(
            id: EntityID<Step> = EntityID(), title: String, instructions: String, requiresPhoto: Bool = false,
            isCheckpoint: Bool = false
        ) {
            self.id = id
            self.title = title
            self.instructions = instructions
            self.requiresPhoto = requiresPhoto
            self.isCheckpoint = isCheckpoint
        }
    }

    public let id: EntityID<Playbook>
    public let authorID: EntityID<UserProfile>
    public let spaceID: EntityID<Space>
    public var title: String
    public var summary: String
    public var tools: [String]
    public var safetyChecks: [SafetyWarning]
    public var steps: [Step]
    public var requiresSeniorApproval: Bool

    public init(
        id: EntityID<Playbook> = EntityID(), authorID: EntityID<UserProfile>, spaceID: EntityID<Space>, title: String, summary: String,
        tools: [String], safetyChecks: [SafetyWarning], steps: [Step], requiresSeniorApproval: Bool
    ) {
        self.id = id
        self.authorID = authorID
        self.spaceID = spaceID
        self.title = title
        self.summary = summary
        self.tools = tools
        self.safetyChecks = safetyChecks
        self.steps = steps
        self.requiresSeniorApproval = requiresSeniorApproval
    }
}

/// One person working through a playbook. The rules live here so no screen can skip a safety check.
public struct PlaybookRun: Codable, Sendable, Hashable, Identifiable {
    public enum State: String, Codable, Sendable { case inProgress, awaitingApproval, completed }
    public enum StepError: Error, Equatable {
        case safetyChecksIncomplete, previousStepsIncomplete, photoRequired, unknownStep
        case stepsIncomplete, notAwaitingApproval, notAllowedToApprove
    }

    public let id: EntityID<PlaybookRun>
    /// A copy, so edits to the playbook never change a job in progress.
    public let playbook: Playbook
    public let technicianID: EntityID<UserProfile>
    public let startedAt: Date
    public private(set) var confirmedSafetyChecks: Set<Int> = []
    public private(set) var completedSteps: Set<EntityID<Playbook.Step>> = []
    public private(set) var photos: [MediaRef] = []
    public private(set) var photoStepIDs: Set<EntityID<Playbook.Step>> = []
    public private(set) var completionNotes = ""
    public private(set) var state: State = .inProgress
    public private(set) var approvedByID: EntityID<UserProfile>?

    public init(id: EntityID<PlaybookRun> = EntityID(), playbook: Playbook, technicianID: EntityID<UserProfile>, startedAt: Date) {
        self.id = id
        self.playbook = playbook
        self.technicianID = technicianID
        self.startedAt = startedAt
    }

    public var safetyChecksComplete: Bool { confirmedSafetyChecks.count == playbook.safetyChecks.count }
    public var allStepsComplete: Bool { completedSteps.count == playbook.steps.count }
    public var nextStep: Playbook.Step? { playbook.steps.first { !completedSteps.contains($0.id) } }

    public mutating func confirmSafetyCheck(at index: Int) {
        guard state == .inProgress, playbook.safetyChecks.indices.contains(index) else { return }
        confirmedSafetyChecks.insert(index)
    }

    public mutating func attachPhoto(_ photo: MediaRef, to stepID: EntityID<Playbook.Step>) throws {
        guard playbook.steps.contains(where: { $0.id == stepID }) else { throw StepError.unknownStep }
        photos.append(photo)
        photoStepIDs.insert(stepID)
    }

    public mutating func complete(_ stepID: EntityID<Playbook.Step>) throws {
        guard safetyChecksComplete else { throw StepError.safetyChecksIncomplete }
        guard let step = playbook.steps.first(where: { $0.id == stepID }) else { throw StepError.unknownStep }
        guard !completedSteps.contains(stepID) else { return }
        guard nextStep?.id == stepID else { throw StepError.previousStepsIncomplete }
        guard !step.requiresPhoto || photoStepIDs.contains(stepID) else { throw StepError.photoRequired }
        completedSteps.insert(stepID)
    }

    public mutating func finish(notes: String) throws {
        guard safetyChecksComplete else { throw StepError.safetyChecksIncomplete }
        guard allStepsComplete else { throw StepError.stepsIncomplete }
        completionNotes = notes
        state = playbook.requiresSeniorApproval ? .awaitingApproval : .completed
    }

    /// The person who did the work can never approve it themselves.
    public mutating func approve(by approverID: EntityID<UserProfile>, role: Role) throws {
        guard state == .awaitingApproval else { throw StepError.notAwaitingApproval }
        guard approverID != technicianID, PermissionPolicy.allows(role, .approvePlaybookRun) else {
            throw StepError.notAllowedToApprove
        }
        approvedByID = approverID
        state = .completed
    }
}
