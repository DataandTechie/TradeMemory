import Foundation
import Observation
import TradeMemoryCore

@MainActor
@Observable
public final class CaptureModel {
    public var note = ""
    public private(set) var recordings: [MediaRef] = []
    public private(set) var failed = false
    public let workspace: Workspace

    public init(workspace: Workspace) { self.workspace = workspace }

    public var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public func addRecording(at url: URL, transcript: String?) async {
        do {
            recordings.append(try await workspace.media.adopt(url, kind: .voice))
            if let transcript, !transcript.isEmpty { note = note.isEmpty ? transcript : note + "\n" + transcript }
        } catch { failed = true }
    }

    public func makeEditor() async -> CardEditorModel {
        let brands = await workspace.repository.knownBrands()
        var draft = FieldNoteDrafter.draft(from: note, knownBrands: brands)
        draft.content.media = recordings
        return CardEditorModel(purpose: .create, content: draft.content, gaps: draft.gaps, workspace: workspace)
    }

    public func reset() {
        note = ""
        recordings = []
        failed = false
    }
}

@MainActor
@Observable
public final class EquipmentModel {
    public private(set) var records: [EquipmentRecord] = []
    public private(set) var failed = false
    public let workspace: Workspace

    public init(workspace: Workspace) { self.workspace = workspace }

    public func observe() async {
        for await _ in await workspace.repository.changes() { records = await workspace.repository.equipment() }
    }

    public func add(_ equipment: EquipmentRef, serial: String, nickname: String) async -> Bool {
        await save(EquipmentRecord(
            ownerID: workspace.repository.userID, equipment: equipment, serialNumber: serial, nickname: nickname,
            createdAt: workspace.now()))
    }

    public func addRepair(_ summary: String, to record: EquipmentRecord) async -> Bool {
        var updated = record
        updated.repairs.insert(EquipmentRecord.Repair(date: workspace.now(), summary: summary), at: 0)
        return await save(updated)
    }

    public func delete(_ record: EquipmentRecord) async {
        do { try await workspace.repository.deleteEquipment(record.id) } catch { failed = true }
    }

    /// Exact model matches first, then other cards for the same brand and category.
    public func relatedCards(for record: EquipmentRecord) async -> [SearchDocument] {
        let all = await workspace.repository.documents(in: .everything).filter { $0.card.status == .published }
        func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let model = key(record.equipment.model)
        let exact = all.filter { document in
            !model.isEmpty && ([document.card.content.equipment.model] + document.evidence.modelsTested).contains { key($0) == model }
        }
        let exactIDs = Set(exact.map(\.card.id))
        let similar = all.filter {
            !exactIDs.contains($0.card.id) && key($0.card.content.equipment.brand) == key(record.equipment.brand)
                && key($0.card.content.equipment.category) == key(record.equipment.category)
        }
        return exact + similar
    }

    private func save(_ record: EquipmentRecord) async -> Bool {
        do {
            try await workspace.repository.saveEquipment(record)
            return true
        } catch {
            failed = true
            return false
        }
    }
}

@MainActor
@Observable
public final class PlaybookListModel {
    public private(set) var playbooks: [Playbook] = []
    public private(set) var runs: [PlaybookRun] = []
    public let workspace: Workspace
    public init(workspace: Workspace) { self.workspace = workspace }

    public func observe() async {
        for await _ in await workspace.repository.changes() {
            playbooks = await workspace.repository.playbooks()
            runs = await workspace.repository.runs()
        }
    }

    public func unfinishedRun(of playbook: Playbook) -> PlaybookRun? {
        runs.first { $0.playbook.id == playbook.id && $0.state == .inProgress }
    }
}

@MainActor
@Observable
public final class PlaybookRunModel {
    public private(set) var run: PlaybookRun
    public private(set) var problem: PlaybookRun.StepError?
    public private(set) var saveFailed = false
    public var completionNotes = ""
    private let workspace: Workspace

    public init(playbook: Playbook, resuming existing: PlaybookRun?, workspace: Workspace) {
        self.workspace = workspace
        run = existing ?? PlaybookRun(playbook: playbook, technicianID: workspace.repository.userID, startedAt: workspace.now())
    }

    public func confirmSafetyCheck(_ index: Int) async { await change { $0.confirmSafetyCheck(at: index) } }
    public func complete(_ step: Playbook.Step) async { await change { try $0.complete(step.id) } }

    public func attachPhoto(_ data: Data, to step: Playbook.Step) async {
        do {
            let photo = try await workspace.media.save(data, kind: .photo, fileExtension: "jpg")
            await change { try $0.attachPhoto(photo, to: step.id) }
        } catch { saveFailed = true }
    }

    public func finish() async {
        let notes = completionNotes
        await change { try $0.finish(notes: notes) }
        if run.state == .completed { workspace.analytics.record(.playbookCompleted) }
    }

    /// Every step is saved as it happens, so a dead battery never loses progress.
    private func change(_ edit: (inout PlaybookRun) throws -> Void) async {
        problem = nil
        saveFailed = false
        var next = run
        do {
            try edit(&next)
        } catch {
            problem = error as? PlaybookRun.StepError
            return
        }
        run = next
        do { try await workspace.repository.saveRun(next) } catch { saveFailed = true }
    }
}

@MainActor
@Observable
public final class ProfileModel {
    public private(set) var profile: UserProfile?
    public private(set) var reputation: Reputation?
    public private(set) var spaces: [(space: Space, role: Role)] = []
    public private(set) var status = SyncStatus()
    public private(set) var myCards: [SearchDocument] = []
    public private(set) var failed = false
    public let workspace: Workspace

    public init(workspace: Workspace) { self.workspace = workspace }

    public func observe() async {
        for await _ in await workspace.repository.changes() { await reload() }
    }

    public func reload() async {
        let repository = workspace.repository
        profile = await repository.me()
        status = await repository.syncStatus()
        reputation = await repository.reputation(of: repository.userID, in: profile?.primaryTrade ?? .applianceRepair)
        myCards = await repository.documents(in: .everything)
            .filter { $0.card.authorID == repository.userID }.sorted { $0.card.updatedAt > $1.card.updatedAt }
        var joined: [(Space, Role)] = []
        for space in await repository.mySpaces() {
            if let role = await repository.role(in: space.id) { joined.append((space, role)) }
        }
        spaces = joined.map { (space: $0.0, role: $0.1) }
    }

    public func syncNow() async { await workspace.repository.sync() }

    public func resolve(_ conflict: MergeConflict, keepingMine fields: Set<CardField>) async {
        await attempt { try await $0.resolve(conflict.id, keepingMine: fields) }
        workspace.syncSoon()
    }

    public func discard(_ item: OutboxItem) async { await attempt { try await $0.discardRejected(item.id) } }

    /// Writes the export to a temporary file for the share sheet.
    public func exportFile() async -> URL? {
        do {
            let data = try await workspace.repository.exportData()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("TradeMemory-export.json")
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            #endif
            return url
        } catch {
            failed = true
            return nil
        }
    }

    private func attempt(_ work: (KnowledgeRepository) async throws -> Void) async {
        do { try await work(workspace.repository) } catch { failed = true }
    }
}
