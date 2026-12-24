import Foundation

/// Turns text read from a rating plate into candidates. The technician always confirms the result.
public struct ModelPlateReading: Sendable, Hashable {
    public var modelCandidates: [String]
    public var serialCandidates: [String]
    /// Characters that cameras confuse, such as 0 and O, appear in the best candidate.
    public var needsCarefulCheck: Bool
}

public enum ModelPlateParser {
    public static func parse(lines: [String]) -> ModelPlateReading {
        var models: [String] = [], serials: [String] = [], unlabelled: [String] = []
        var pending: Label?
        for line in lines.map({ $0.trimmingCharacters(in: .whitespaces) }) where !line.isEmpty {
            var foundLabel = false
            if let value = value(after: .model, in: line) {
                foundLabel = true
                if value.isEmpty { pending = .model } else { models.append(value); pending = nil }
            }
            if let value = value(after: .serial, in: line) {
                foundLabel = true
                if value.isEmpty { pending = .serial } else { serials.append(value); pending = nil }
            }
            guard !foundLabel, let code = plausibleCode(line) else { continue }
            switch pending {
            case .model: models.append(code)
            case .serial: serials.append(code)
            case nil: unlabelled.append(code)
            }
            pending = nil
        }
        if models.isEmpty { models = unlabelled }
        let best = models.first ?? ""
        return ModelPlateReading(
            modelCandidates: unique(models), serialCandidates: unique(serials),
            needsCarefulCheck: best.contains { "0O1I5S8B2Z".contains($0) })
    }

    private enum Label { case model, serial }

    private static func value(after label: Label, in line: String) -> String? {
        let upper = line.uppercased()
        let match = switch label {
        case .model: upper.firstMatch(of: /\b(?:MODEL|MOD|M\/N)\b\.?(?: ?(?:NO\b|NUMBER\b|#))?[.:# ]*([A-Z0-9\-\/\.]*)/)
        case .serial: upper.firstMatch(of: /\b(?:SERIAL|SER|S\/N)\b\.?(?: ?(?:NO\b|NUMBER\b|#))?[.:# ]*([A-Z0-9\-\/\.]*)/)
        }
        return match.map { plausibleCode(String($0.1)) ?? "" }
    }

    /// Model and serial numbers mix digits in, are at least five characters, and are not ratings like "120V".
    private static func plausibleCode(_ text: String) -> String? {
        let code = text.uppercased().trimmingCharacters(in: CharacterSet(charactersIn: ".:# "))
        guard code.wholeMatch(of: /[A-Z0-9][A-Z0-9\-\/\.]{4,24}/) != nil,
              code.contains(where: \.isNumber),
              code.wholeMatch(of: /[\d\.\-\/]+(V|VAC|HZ|A|W|KW|BTU|OZ|PSI|LBS|KG)?/) == nil || code.allSatisfy(\.isNumber) && code.count >= 7
        else { return nil }
        return code
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        return values.filter { seen.insert($0).inserted }
    }
}
