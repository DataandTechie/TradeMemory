import Foundation

public struct UserProfile: Codable, Sendable, Hashable, Identifiable {
    public let id: EntityID<UserProfile>
    public var displayName: String
    public var primaryTrade: Trade
    public var skillLevel: SkillLevel
    /// ISO 3166-1 alpha-2. Country only: the app never needs precise location.
    public var countryCode: String
    /// ISO 3166-2 subdivision, volunteered by the user, e.g. "US-TX".
    public var subdivisionCode: String?
    public var languageCodes: [String]
    public var interests: [String]
    public var visibility: ProfileVisibility
    public var measurement: MeasurementPreference
    public var qualifications: [Qualification]
    public var joinedAt: Date
    public var suspendedAt: Date?

    public init(
        id: EntityID<UserProfile> = EntityID(), displayName: String, primaryTrade: Trade = .applianceRepair,
        skillLevel: SkillLevel = .journeyman, countryCode: String = "US", subdivisionCode: String? = nil,
        languageCodes: [String] = ["en"], interests: [String] = [], visibility: ProfileVisibility = .publicProfile,
        measurement: MeasurementPreference = .usCustomary, qualifications: [Qualification] = [],
        joinedAt: Date, suspendedAt: Date? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.primaryTrade = primaryTrade
        self.skillLevel = skillLevel
        self.countryCode = countryCode
        self.subdivisionCode = subdivisionCode
        self.languageCodes = languageCodes
        self.interests = interests
        self.visibility = visibility
        self.measurement = measurement
        self.qualifications = qualifications
        self.joinedAt = joinedAt
        self.suspendedAt = suspendedAt
    }

    public var isSuspended: Bool { suspendedAt != nil }

    /// A person may add a qualification, but only the server can verify one or lift a suspension.
    mutating func keepServerControlledFields(of server: UserProfile) {
        suspendedAt = server.suspendedAt
        joinedAt = server.joinedAt
        let trusted = Dictionary(server.qualifications.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        qualifications = qualifications.map { mine in
            if let known = trusted[mine.id] { return known }
            var claimed = mine
            claimed.status = .selfReported
            return claimed
        }
    }
}

public struct Qualification: Codable, Sendable, Hashable, Identifiable {
    public enum Status: String, Codable, Sendable { case selfReported, underReview, verified, expired }
    public let id: EntityID<Qualification>
    public var title: String
    public var trade: Trade
    public var status: Status

    public init(id: EntityID<Qualification> = EntityID(), title: String, trade: Trade, status: Status) {
        self.id = id
        self.title = title
        self.trade = trade
        self.status = status
    }
}

public struct Space: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable { case publicCommunity, companyWorkspace, inviteOnlyTeam }
    public let id: EntityID<Space>
    public var name: String
    public var kind: Kind
    public var trade: Trade

    public init(id: EntityID<Space> = EntityID(), name: String, kind: Kind, trade: Trade) {
        self.id = id
        self.name = name
        self.kind = kind
        self.trade = trade
    }

    public var isPrivate: Bool { kind != .publicCommunity }
}

public enum Role: String, Codable, Sendable, CaseIterable {
    case owner, admin, expert, technician, apprentice, viewer
}

public struct Membership: Codable, Sendable, Hashable {
    public let userID: EntityID<UserProfile>
    public let spaceID: EntityID<Space>
    public var role: Role

    public init(userID: EntityID<UserProfile>, spaceID: EntityID<Space>, role: Role) {
        self.userID = userID
        self.spaceID = spaceID
        self.role = role
    }
}
