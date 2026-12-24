import Foundation
import Observation
import TradeMemoryCore

@MainActor
@Observable
public final class CardDetailModel {
    public let cardID: EntityID<KnowledgeCard>
    public private(set) var document: SearchDocument?
    public private(set) var confirmations: [FieldConfirmation] = []
    public private(set) var comments: [CardComment] = []
    public private(set) var names: [EntityID<UserProfile>: String] = [:]
    public private(set) var reputation: Reputation?
    public private(set) var canEdit = false
    public private(set) var isMine = false
    public private(set) var isFollowingAuthor = false
    public private(set) var isFollowingBrand = false
    public private(set) var isMissing = false
    public private(set) var actionFailed = false
    public let workspace: Workspace

    public init(cardID: EntityID<KnowledgeCard>, workspace: Workspace) {
        self.cardID = cardID
        self.workspace = workspace
    }

    public func observe() async {
        workspace.analytics.record(.cardOpened)
        for await _ in await workspace.repository.changes() { await reload() }
    }

    public func reload() async {
        let repository = workspace.repository
        guard let document = await repository.card(cardID) else {
            self.document = nil
            isMissing = true
            return
        }
        let card = document.card
        confirmations = await repository.confirmations(for: cardID)
        comments = await repository.comments(for: cardID)
        var names: [EntityID<UserProfile>: String] = [:]
        let people = confirmations.map(\.technicianID) + comments.map(\.authorID) + card.revisions.map(\.editorID)
        for person in Set(people) { names[person] = await repository.profile(person)?.displayName }
        self.names = names
        reputation = await repository.reputation(of: card.authorID, in: card.content.trade)
        canEdit = await repository.canEdit(cardID)
        isMine = card.authorID == repository.userID
        let follows = await repository.preferences().follows
        isFollowingAuthor = follows.experts.contains(card.authorID)
        isFollowingBrand = follows.brands.contains(card.content.equipment.brand)
        self.document = document
        isMissing = false
    }

    public func addComment(_ text: String, kind: CardComment.Kind) async -> Bool {
        await perform { try await $0.comment(on: self.cardID, kind: kind, text: text) }
    }

    public func report(_ reason: ContentReport.Reason, details: String) async -> Bool {
        let sent = await perform { try await $0.report(self.cardID, reason: reason, details: details) }
        if sent && reason == .unsafeInstructions { workspace.analytics.record(.unsafeReportSubmitted) }
        return sent
    }

    public func toggleFollowAuthor() async {
        guard let author = document?.card.authorID else { return }
        _ = await perform { try await $0.savePreferences { $0.follows.experts.formSymmetricDifference([author]) } }
    }

    public func toggleFollowBrand() async {
        guard let brand = document?.card.content.equipment.brand, !brand.isEmpty else { return }
        _ = await perform { try await $0.savePreferences { $0.follows.brands.formSymmetricDifference([brand]) } }
    }

    public func blockAuthor() async {
        guard let author = document?.card.authorID, !isMine else { return }
        _ = await perform { try await $0.savePreferences { $0.blockedUserIDs.insert(author) } }
    }

    /// Nil means the request itself failed.
    public func submitForPublishing() async -> PublishDecision? {
        do {
            let decision = try await workspace.repository.submitForPublishing(cardID)
            workspace.syncSoon()
            return decision
        } catch {
            actionFailed = true
            return nil
        }
    }

    public func clearFailure() { actionFailed = false }

    private func perform(_ work: (KnowledgeRepository) async throws -> Void) async -> Bool {
        do {
            try await work(workspace.repository)
            workspace.syncSoon()
            return true
        } catch {
            actionFailed = true
            return false
        }
    }
}

@MainActor
@Observable
public final class FieldReportModel {
    public var outcome: FieldOutcome?
    public var modelTested: String
    public var note = ""
    public private(set) var isSaving = false
    public private(set) var failed = false
    private let cardID: EntityID<KnowledgeCard>
    private let workspace: Workspace

    public init(card: KnowledgeCard, workspace: Workspace) {
        cardID = card.id
        modelTested = card.content.equipment.model
        self.workspace = workspace
    }

    public var needsNote: Bool {
        (outcome?.requiresNote ?? false) && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    public var canSubmit: Bool { outcome != nil && !needsNote && !isSaving }

    public func submit() async -> Bool {
        guard let outcome, canSubmit else { return false }
        isSaving = true
        failed = false
        defer { isSaving = false }
        do {
            try await workspace.repository.confirm(cardID, outcome: outcome, modelTested: modelTested, note: note)
            workspace.analytics.record(.fieldReportSubmitted)
            workspace.syncSoon()
            return true
        } catch {
            failed = true
            return false
        }
    }
}

/// Edits a new or existing card. List fields are edited as one entry per line.
@MainActor
@Observable
public final class CardEditorModel {
    public enum Purpose: Sendable { case create, edit(EntityID<KnowledgeCard>) }

    public var content: CardContent
    public var symptoms: String
    public var diagnosticSteps: String
    public var solution: String
    public var parts: String
    public var tools: String
    public var tags: String
    public var changeNote = ""
    public var spaceID: EntityID<Space>?
    public private(set) var spaces: [Space] = []
    public private(set) var gaps: [FieldNoteDraft.Gap]
    public private(set) var isSaving = false
    public private(set) var failed = false
    public let purpose: Purpose
    public let workspace: Workspace

    public init(purpose: Purpose, content: CardContent = CardContent(), gaps: [FieldNoteDraft.Gap] = [], workspace: Workspace) {
        self.purpose = purpose
        self.content = content
        self.gaps = gaps
        self.workspace = workspace
        symptoms = content.symptoms.joined(separator: "\n")
        diagnosticSteps = content.diagnosticSteps.joined(separator: "\n")
        solution = content.solution.joined(separator: "\n")
        parts = content.parts.map { [$0.name, $0.partNumber].compactMap(\.self).joined(separator: " | ") }.joined(separator: "\n")
        tools = content.tools.joined(separator: "\n")
        tags = content.tags.joined(separator: ", ")
    }

    public func prepare() async {
        spaces = await workspace.repository.mySpaces()
        // Private first: sharing publicly is always a deliberate choice.
        if spaceID == nil { spaceID = (spaces.first(where: \.isPrivate) ?? spaces.first)?.id }
    }

    public var assembled: CardContent {
        var result = content
        result.symptoms = Self.lines(symptoms)
        result.diagnosticSteps = Self.lines(diagnosticSteps)
        result.solution = Self.lines(solution)
        result.parts = Self.lines(parts).map { line in
            let pieces = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            return Part(name: pieces.first ?? line, partNumber: pieces.count > 1 && !pieces[1].isEmpty ? pieces[1] : nil)
        }
        result.tools = Self.lines(tools)
        result.tags = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        result.failedAttempts.removeAll { $0.tried.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        result.warnings.removeAll { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return result
    }

    /// Hazards found in the text that have no warning yet.
    public var missingWarnings: [Hazard] {
        let found = SafetyClassifier.hazards(in: assembled), warned = Set(content.warnings.map(\.hazard))
        return Hazard.allCases.filter { $0.needsQualifiedPerson && found.contains($0) && !warned.contains($0) }
    }

    public var canSave: Bool {
        !isSaving && !content.title.trimmingCharacters(in: .whitespaces).isEmpty && (spaceID != nil || !isCreating)
    }
    public var isCreating: Bool { if case .create = purpose { true } else { false } }

    public func addWarning(_ hazard: Hazard) { content.warnings.append(SafetyWarning(hazard: hazard, text: "")) }
    public func addFailedAttempt() { content.failedAttempts.append(FailedAttempt(tried: "")) }

    public func attachPhoto(_ data: Data) async {
        do {
            content.media.append(try await workspace.media.save(data, kind: .photo, fileExtension: "jpg"))
        } catch { failed = true }
    }

    public func save() async -> EntityID<KnowledgeCard>? {
        guard canSave else { return nil }
        isSaving = true
        failed = false
        defer { isSaving = false }
        do {
            switch purpose {
            case .create:
                guard let spaceID else { return nil }
                let card = try await workspace.repository.createDraft(assembled, in: spaceID)
                workspace.analytics.record(.cardCreated)
                workspace.syncSoon()
                return card.id
            case .edit(let id):
                try await workspace.repository.edit(id, content: assembled, changeNote: changeNote)
                workspace.syncSoon()
                return id
            }
        } catch {
            failed = true
            return nil
        }
    }

    private static func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
