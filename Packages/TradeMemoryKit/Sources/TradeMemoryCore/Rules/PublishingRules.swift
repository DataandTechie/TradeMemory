import Foundation

/// Finds hazards and dangerous shortcuts in the author's own words. It adds caution and never removes it.
public enum SafetyClassifier {
    private static let hazardTerms: [(Hazard, [String])] = [
        (.gas, ["gas valve", "gas line", "igniter", "burner", "propane", "natural gas", "pilot"]),
        (.refrigerant, ["refrigerant", "sealed system", "compressor", "r-134a", "r134a", "r-600a", "r600a", "evacuate and charge"]),
        (.electrical, ["voltage", "volt", "live", "capacitor", "control board", "wiring", "terminal", "element", "continuity"]),
        (.moving, ["drum", "belt", "motor", "blade", "pulley"]),
        (.heat, ["hot surface", "oven", "heater", "heating"]),
        (.water, ["drain", "leak", "inlet valve", "hose"]),
        (.chemical, ["descaler", "solvent", "bleach", "acid"]),
    ]

    private static let shortcutVerbs = ["bypass", "jump out", "jumper", "defeat", "disable", "remove the ground"]
    private static let protectiveParts = [
        "thermal fuse", "thermostat", "limit", "door switch", "lid switch", "lid lock", "interlock",
        "ground", "flame sensor", "pressure relief", "safety", "gfci", "breaker",
    ]

    private static func allText(_ content: CardContent) -> [String] {
        [content.title, content.problem] + content.diagnosticSteps + content.solution
            + content.failedAttempts.flatMap { [$0.tried, $0.whatWorked] }
    }

    public static func hazards(in content: CardContent) -> Set<Hazard> {
        let text = allText(content).joined(separator: " ").lowercased()
        return Set(hazardTerms.filter { entry in entry.1.contains { text.containsPhrase($0) } }.map(\.0))
    }

    /// Instructions that appear to defeat a protective device. A person must judge them.
    public static func possibleBypassInstructions(in content: CardContent) -> [String] {
        (content.diagnosticSteps + content.solution).filter { step in
            let text = step.lowercased()
            return shortcutVerbs.contains { text.contains($0) } && protectiveParts.contains { text.contains($0) }
        }
    }
}

/// Spots details that could identify a customer or company before a card becomes public.
public enum PrivacyScanner {
    public enum Finding: String, Sendable, Hashable, CaseIterable { case email, phoneNumber, streetAddress, serialNumber }

    public static func findings(in content: CardContent) -> Set<Finding> {
        var pieces = [content.title, content.problem] + content.symptoms + content.diagnosticSteps + content.solution
        pieces += content.failedAttempts.flatMap { [$0.tried, $0.whyItFailed, $0.misleadingSymptom, $0.whatWorked, $0.avoid] }
        pieces += content.warnings.map(\.text) + content.regionalNotes.map(\.text) + content.media.map(\.caption)
        pieces += content.tags
        return findings(in: pieces.joined(separator: "\n"))
    }

    public static func findings(in text: String) -> Set<Finding> {
        var result: Set<Finding> = []
        if text.contains(/[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}/) { result.insert(.email) }
        if text.contains(/(\+?\d{1,2}[ .\-]?)?\(?\d{3}\)?[ .\-]\d{3}[ .\-]\d{4}/) { result.insert(.phoneNumber) }
        if text.contains(/\b\d{1,5} [A-Z][a-z]+( [A-Z][a-z]+)? (St|Street|Ave|Avenue|Rd|Road|Dr|Drive|Ln|Lane|Blvd|Way|Ct)\b/) {
            result.insert(.streetAddress)
        }
        if text.contains(/(?i)\b(serial( number| no\.?)?|s\/n)[ :#]*[a-z]*\d[a-z0-9]{4,}/) { result.insert(.serialNumber) }
        return result
    }
}

public enum PublishIssue: Sendable, Hashable {
    case missingTitle, missingProblem, missingEquipment, missingSolution
    case missingWarning(Hazard)
    case privateDetails(PrivacyScanner.Finding)
    case notPermitted
}

public enum PublishDecision: Sendable, Hashable {
    case blocked([PublishIssue])
    case needsExpertReview(ReviewReason)
    case publish

    public enum ReviewReason: String, Sendable, Hashable { case gasOrRefrigerant, possibleSafetyBypass }
}

public enum PublishingRules {
    public static func evaluate(_ content: CardContent, isPrivateSpace: Bool) -> PublishDecision {
        var issues: [PublishIssue] = []
        if content.title.isBlank { issues.append(.missingTitle) }
        if content.problem.isBlank { issues.append(.missingProblem) }
        if content.equipment.brand.isBlank || content.equipment.category.isBlank { issues.append(.missingEquipment) }
        // An unsolved card is still useful when it records what failed.
        if content.solution.allSatisfy(\.isBlank) && content.failedAttempts.isEmpty { issues.append(.missingSolution) }

        let detected = SafetyClassifier.hazards(in: content)
        let warned = Set(content.warnings.filter { !$0.text.isBlank }.map(\.hazard))
        for hazard in Hazard.allCases where hazard.needsQualifiedPerson && detected.contains(hazard) && !warned.contains(hazard) {
            issues.append(.missingWarning(hazard))
        }
        if !isPrivateSpace {
            for finding in PrivacyScanner.Finding.allCases where PrivacyScanner.findings(in: content).contains(finding) {
                issues.append(.privateDetails(finding))
            }
        }
        guard issues.isEmpty else { return .blocked(issues) }

        if !SafetyClassifier.possibleBypassInstructions(in: content).isEmpty {
            return .needsExpertReview(.possibleSafetyBypass)
        }
        if !detected.union(warned).isDisjoint(with: [.gas, .refrigerant]) {
            return .needsExpertReview(.gasOrRefrigerant)
        }
        return .publish
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }

    /// Whole-word phrase match on already lowercased text, so "live" does not match "deliver".
    func containsPhrase(_ phrase: String) -> Bool {
        var start = startIndex
        while let range = range(of: phrase, range: start..<endIndex) {
            let before = range.lowerBound == startIndex ? nil : self[index(before: range.lowerBound)]
            let after = range.upperBound == endIndex ? nil : self[range.upperBound]
            let endsCleanly = after.map { !$0.isLetter || $0 == "s" } ?? true
            if !(before?.isLetter ?? false) && endsCleanly { return true }
            start = range.upperBound
        }
        return false
    }
}
