import Foundation

/// Sorts a technician's own sentences into card fields. It never writes new text.
public struct FieldNoteDraft: Sendable, Hashable {
    public enum Gap: String, Sendable, CaseIterable {
        case brand, model, problem, solution, whyItFailed, safetyWarning
    }
    public var content: CardContent
    public let gaps: [Gap]
}

public enum FieldNoteDrafter {
    private static let failureCues = [
        "didn't work", "did not work", "didn't fix", "did not fix", "didn't help", "did not help", "wasted", "tried",
        "no change", "still had", "turned out not",
    ]
    private static let reasonCues = ["because", "turned out not", "the real cause", "wasn't the problem", "was not the problem"]
    private static let solutionCues = [
        "fixed", "replaced", "cleaned", "cleared", "solved", "that did it", "swapped", "tightened", "reseated", "unclogged",
    ]
    private static let checkCues = ["checked", "tested", "measured", "metered", "inspected", "looked at", "ran a"]
    private static let avoidCues = ["don't ", "do not ", "never ", "avoid ", "make sure not"]

    public static func draft(from note: String, knownBrands: Set<String>, equipment: EquipmentRef? = nil) -> FieldNoteDraft {
        var content = CardContent()
        content.equipment = equipment ?? EquipmentRef(brand: "", model: "", category: "")
        let lowerNote = note.lowercased()
        if content.equipment.brand.isEmpty,
           let brand = knownBrands.sorted().first(where: { lowerNote.containsPhrase($0.lowercased()) }) {
            content.equipment.brand = brand
        }
        if let match = note.firstMatch(of: /(?i)\b(?:error|code|fault)(?: code)?[ :]+([A-Z]{0,2}[ -]?\d{1,3}[A-Z]?)\b/) {
            content.errorCode = String(match.1).uppercased().filter { !$0.isWhitespace }
        }
        if content.equipment.model.isEmpty, let match = note.firstMatch(of: /(?i)\bmodel(?: number)?[ :#]+([A-Z0-9][A-Z0-9\-\/]{3,})/),
           match.1.contains(where: \.isNumber) {
            content.equipment.model = String(match.1).uppercased()
        }

        var failed: [FailedAttempt] = []
        var leftovers: [String] = []
        for sentence in sentences(note) {
            let text = sentence.lowercased()
            func has(_ cues: [String]) -> Bool { cues.contains { text.contains($0) } }
            if has(avoidCues), !failed.isEmpty {
                failed[failed.count - 1].avoid = joined(failed[failed.count - 1].avoid, sentence)
            } else if has(failureCues) {
                failed.append(FailedAttempt(tried: sentence))
            } else if has(reasonCues), !failed.isEmpty, failed[failed.count - 1].whyItFailed.isEmpty {
                failed[failed.count - 1].whyItFailed = sentence
            } else if has(solutionCues) {
                content.solution.append(sentence)
            } else if has(checkCues) {
                content.diagnosticSteps.append(sentence)
            } else {
                leftovers.append(sentence)
            }
        }
        content.failedAttempts = failed
        content.problem = leftovers.joined(separator: " ")
        content.title = String((leftovers.first ?? "").prefix(80))

        var gaps: [FieldNoteDraft.Gap] = []
        if content.equipment.brand.isEmpty { gaps.append(.brand) }
        if content.equipment.model.isEmpty { gaps.append(.model) }
        if content.problem.isEmpty { gaps.append(.problem) }
        if content.solution.isEmpty { gaps.append(.solution) }
        if failed.contains(where: \.whyItFailed.isEmpty) { gaps.append(.whyItFailed) }
        if SafetyClassifier.hazards(in: content).contains(where: \.needsQualifiedPerson) { gaps.append(.safetyWarning) }
        return FieldNoteDraft(content: content, gaps: gaps)
    }

    static func sentences(_ note: String) -> [String] {
        // Split after end punctuation only when a space follows, so "3.5 ohms" stays whole.
        var result: [String] = []
        var current = ""
        var previous: Character = " "
        for character in note {
            if character.isNewline || (character == " " && ".!?".contains(previous)) {
                result.append(current)
                current = ""
            } else {
                current.append(character)
            }
            previous = character
        }
        result.append(current)
        return result.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func joined(_ a: String, _ b: String) -> String { a.isEmpty ? b : a + " " + b }
}
