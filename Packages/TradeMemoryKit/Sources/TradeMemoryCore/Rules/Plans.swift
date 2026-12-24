import Foundation

public enum Plan: String, Codable, Sendable, CaseIterable, Identifiable {
    case free, professional, smallTeam
    public var id: Self { self }

    /// Product identifiers to create in App Store Connect. Prices always come from StoreKit.
    public var productIDs: [String] {
        switch self {
        case .free: []
        case .professional: ["com.example.tradememory.pro.monthly", "com.example.tradememory.pro.yearly"]
        case .smallTeam: ["com.example.tradememory.team.monthly"]
        }
    }

    public static func plan(forProductID id: String) -> Plan? { allCases.first { $0.productIDs.contains(id) } }
}

public enum Feature: String, Sendable, CaseIterable {
    // Safety and trust are never paid features.
    case readCards, safetyWarnings, fieldReports, reportUnsafeContent, exportData, deleteAccount
    case unlimitedOfflineCards, privateTeamSpace, memberRoles

    public func isIncluded(in plan: Plan) -> Bool {
        switch self {
        case .readCards, .safetyWarnings, .fieldReports, .reportUnsafeContent, .exportData, .deleteAccount: true
        case .unlimitedOfflineCards: plan != .free
        case .privateTeamSpace, .memberRoles: plan == .smallTeam
        }
    }
}
