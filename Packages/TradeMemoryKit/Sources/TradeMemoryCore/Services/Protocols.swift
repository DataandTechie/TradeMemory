import Foundation

public struct Session: Codable, Sendable, Hashable {
    public let userID: EntityID<UserProfile>
    public let token: String
    public init(userID: EntityID<UserProfile>, token: String) {
        self.userID = userID
        self.token = token
    }
}

public enum SignInMethod: Sendable, Hashable {
    /// The identity token and nonce are verified by the server, never trusted by the app.
    case apple(identityToken: Data, nonce: String)
    case emailCode(email: String, code: String)
}

public enum AuthError: Error, Equatable, Sendable { case invalidCode, invalidEmail, cancelled, unavailable }

public protocol AuthService: Sendable {
    func requestEmailCode(for email: String) async throws
    func signIn(_ method: SignInMethod) async throws -> Session
    func signOut(_ session: Session) async
    func deleteAccount(_ session: Session) async throws
}

public protocol SessionVault: Sendable {
    func load() async throws -> Session?
    func save(_ session: Session) async throws
    func clear() async throws
}

/// The app's whole analytics vocabulary. There is no free text, so private data has no way in.
public enum AnalyticsEvent: String, Sendable, CaseIterable {
    case onboardingCompleted, searchPerformed, searchHadNoResults, cardOpened, fieldReportSubmitted
    case cardCreated, playbookCompleted, unsafeReportSubmitted
}

public protocol AnalyticsClient: Sendable { func record(_ event: AnalyticsEvent) }

public struct DisabledAnalytics: AnalyticsClient {
    public init() {}
    public func record(_ event: AnalyticsEvent) {}
}

public actor InMemorySessionVault: SessionVault {
    private var session: Session?
    public init(session: Session? = nil) { self.session = session }
    public func load() -> Session? { session }
    public func save(_ session: Session) { self.session = session }
    public func clear() { session = nil }
}
