import Foundation

public enum Trade: String, Codable, Sendable, CaseIterable, Identifiable {
    case applianceRepair, hvac, electrical, automotive, industrialMaintenance
    case construction, restaurantEquipment, agriculturalEquipment
    public var id: Self { self }

    /// Trades open at launch. The others are modelled but not offered yet.
    public static let launchTrades: [Trade] = [.applianceRepair]
}

public enum SkillLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    case apprentice, journeyman, senior, master
    public var id: Self { self }
}

public enum ProfileVisibility: String, Codable, Sendable, CaseIterable, Identifiable {
    case publicProfile, teamOnly, both
    public var id: Self { self }
}

public enum MeasurementPreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case usCustomary, metric
    public var id: Self { self }

    public static func suggested(forRegion code: String) -> MeasurementPreference {
        code.uppercased() == "US" ? .usCustomary : .metric
    }
}

/// Work that can injure or kill, or that commonly needs a license or certification.
public enum Hazard: String, Codable, Sendable, CaseIterable, Identifiable {
    case electrical, gas, refrigerant, moving, heat, water, chemical
    public var id: Self { self }

    public var needsQualifiedPerson: Bool {
        switch self {
        case .electrical, .gas, .refrigerant: true
        case .moving, .heat, .water, .chemical: false
        }
    }
}
