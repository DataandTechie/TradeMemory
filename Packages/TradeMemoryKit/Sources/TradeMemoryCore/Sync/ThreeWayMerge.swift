import Foundation

public enum CardField: String, Codable, Sendable, CaseIterable, Hashable {
    case title, problem, equipment, errorCode, symptoms, diagnosticSteps, solution, parts, tools
    case estimatedMinutes, warnings, documents, regionalNotes, failedAttempts, media, tags, trade
}

/// Two people changed the same field. Both texts are kept until a person chooses.
public struct MergeConflict: Codable, Sendable, Hashable, Identifiable {
    public let id: EntityID<MergeConflict>
    public let cardID: EntityID<KnowledgeCard>
    public let mine: CardRevision
    public let theirs: CardRevision
    /// Everything that merged cleanly, holding the server's text in the conflicting fields.
    public let merged: CardContent
    public let fields: [CardField]

    public func resolved(keepingMine: Set<CardField>) -> CardContent {
        var result = merged
        for field in fields where keepingMine.contains(field) { ThreeWayMerge.copy(field, from: mine.content, to: &result) }
        return result
    }
}

public enum ThreeWayMerge {
    public static func merge(base: CardContent, mine: CardContent, theirs: CardContent) -> (CardContent, [CardField]) {
        var result = theirs
        var conflicts: [CardField] = []
        for field in CardField.allCases {
            switch field {
            case .title: scalar(\.title, field)
            case .problem: scalar(\.problem, field)
            case .equipment: scalar(\.equipment, field)
            case .errorCode: scalar(\.errorCode, field)
            case .estimatedMinutes: scalar(\.estimatedMinutes, field)
            case .trade: scalar(\.trade, field)
            // Order carries meaning in procedures, so two different edits always need a person.
            case .diagnosticSteps: scalar(\.diagnosticSteps, field)
            case .solution: scalar(\.solution, field)
            case .symptoms: list(\.symptoms, field)
            case .parts: list(\.parts, field)
            case .tools: list(\.tools, field)
            case .documents: list(\.documents, field)
            case .regionalNotes: list(\.regionalNotes, field)
            case .media: list(\.media, field)
            case .tags: list(\.tags, field)
            case .warnings: warnings()
            case .failedAttempts: attempts()
            }
        }
        return (result, conflicts)

        func scalar<Value: Equatable>(_ path: WritableKeyPath<CardContent, Value>, _ field: CardField) {
            let (b, m, t) = (base[keyPath: path], mine[keyPath: path], theirs[keyPath: path])
            if m == t || m == b { return }
            if t == b { result[keyPath: path] = m } else { conflicts.append(field) }
        }

        func list<Value: Hashable>(_ path: WritableKeyPath<CardContent, [Value]>, _ field: CardField) {
            let (b, m, t) = (base[keyPath: path], mine[keyPath: path], theirs[keyPath: path])
            if m == t || m == b { return }
            if t == b { result[keyPath: path] = m; return }
            let removed = Set(b).subtracting(m)
            result[keyPath: path] = t.filter { !removed.contains($0) } + m.filter { !b.contains($0) && !t.contains($0) }
        }

        // A warning is only dropped when both people dropped it.
        func warnings() {
            let (b, m, t) = (base.warnings, mine.warnings, theirs.warnings)
            if m == t || m == b { return }
            result.warnings = t == b ? m : t + m.filter { !t.contains($0) }
        }

        func attempts() {
            let (b, m, t) = (base.failedAttempts, mine.failedAttempts, theirs.failedAttempts)
            if m == t || m == b { return }
            if t == b { result.failedAttempts = m; return }
            let baseByID = Dictionary(b.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            let mineByID = Dictionary(m.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            var clash = false
            var combined: [FailedAttempt] = t.compactMap { item in
                guard let original = baseByID[item.id] else { return item }
                guard let my = mineByID[item.id] else {
                    if item != original { clash = true; return item }
                    return nil
                }
                if my == original || my == item { return item }
                if item == original { return my }
                clash = true
                return item
            }
            for my in m where !t.contains(where: { $0.id == my.id }) {
                if let original = baseByID[my.id] {
                    if my != original { clash = true }
                } else {
                    combined.append(my)
                }
            }
            result.failedAttempts = combined
            if clash { conflicts.append(.failedAttempts) }
        }
    }

    static func copy(_ field: CardField, from source: CardContent, to target: inout CardContent) {
        switch field {
        case .title: target.title = source.title
        case .problem: target.problem = source.problem
        case .equipment: target.equipment = source.equipment
        case .errorCode: target.errorCode = source.errorCode
        case .symptoms: target.symptoms = source.symptoms
        case .diagnosticSteps: target.diagnosticSteps = source.diagnosticSteps
        case .solution: target.solution = source.solution
        case .parts: target.parts = source.parts
        case .tools: target.tools = source.tools
        case .estimatedMinutes: target.estimatedMinutes = source.estimatedMinutes
        case .warnings: target.warnings = source.warnings
        case .documents: target.documents = source.documents
        case .regionalNotes: target.regionalNotes = source.regionalNotes
        case .failedAttempts: target.failedAttempts = source.failedAttempts
        case .media: target.media = source.media
        case .tags: target.tags = source.tags
        case .trade: target.trade = source.trade
        }
    }
}
