import Foundation
import Observation
import TradeMemoryCore

@MainActor
@Observable
public final class SignInModel {
    public enum Step: Hashable, Sendable { case chooseMethod, enterCode }
    public var email = ""
    public var code = ""
    public private(set) var step: Step = .chooseMethod
    public private(set) var isWorking = false
    public private(set) var error: AuthError?

    private let auth: any AuthService
    private let onSession: @MainActor (Session) async -> Void

    public init(auth: any AuthService, onSession: @escaping @MainActor (Session) async -> Void) {
        self.auth = auth
        self.onSession = onSession
    }

    public func requestCode() async {
        let address = email.trimmingCharacters(in: .whitespaces)
        await run {
            try await self.auth.requestEmailCode(for: address)
            self.step = .enterCode
        }
    }

    public func submitCode() async {
        let method = SignInMethod.emailCode(
            email: email.trimmingCharacters(in: .whitespaces), code: code.trimmingCharacters(in: .whitespaces))
        await run { await self.onSession(try await self.auth.signIn(method)) }
    }

    public func signInWithApple(identityToken: Data, nonce: String) async {
        await run { await self.onSession(try await self.auth.signIn(.apple(identityToken: identityToken, nonce: nonce))) }
    }

    public func appleSignInFailed(cancelled: Bool) { error = cancelled ? nil : .unavailable }

    public func changeEmail() {
        code = ""
        error = nil
        step = .chooseMethod
    }

    private func run(_ work: @MainActor () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        error = nil
        defer { isWorking = false }
        do { try await work() } catch { self.error = error as? AuthError ?? .unavailable }
    }
}

@MainActor
@Observable
public final class OnboardingModel {
    public enum Step: Int, CaseIterable, Sendable { case trade, region, profile, rules }

    public private(set) var step: Step = .trade
    public var trade: Trade = .applianceRepair
    public var skillLevel: SkillLevel = .journeyman
    public var interests: Set<String> = []
    public var countryCode: String {
        didSet { if countryCode != oldValue { measurement = .suggested(forRegion: countryCode) } }
    }
    public var languageCodes: Set<String>
    public var measurement: MeasurementPreference
    public var displayName = ""
    public var visibility: ProfileVisibility = .publicProfile
    public var acceptsSafetyRules = false
    public var acceptsContentRules = false
    public private(set) var saveFailed = false

    /// Appliance categories offered as interests, in English; the app shows a localized label.
    public static let categories = ["Dishwasher", "Dryer", "Range", "Refrigerator", "Washer"]

    private let workspace: Workspace

    public init(workspace: Workspace, countryCode: String, languageCode: String) {
        self.workspace = workspace
        self.countryCode = countryCode
        measurement = .suggested(forRegion: countryCode)
        languageCodes = [languageCode]
    }

    public var canContinue: Bool {
        switch step {
        case .trade: true
        case .region: !languageCodes.isEmpty
        case .profile: !displayName.trimmingCharacters(in: .whitespaces).isEmpty
        case .rules: acceptsSafetyRules && acceptsContentRules
        }
    }

    public func back() { if let previous = Step(rawValue: step.rawValue - 1) { step = previous } }

    /// Returns true when onboarding is finished and saved.
    public func advance() async -> Bool {
        guard canContinue else { return false }
        if let next = Step(rawValue: step.rawValue + 1) {
            step = next
            return false
        }
        let profile = UserProfile(
            id: workspace.repository.userID, displayName: displayName.trimmingCharacters(in: .whitespaces),
            primaryTrade: trade, skillLevel: skillLevel, countryCode: countryCode, languageCodes: languageCodes.sorted(),
            interests: interests.sorted(), visibility: visibility, measurement: measurement, joinedAt: workspace.now())
        do {
            try await workspace.repository.saveProfile(profile)
            return true
        } catch {
            saveFailed = true
            return false
        }
    }
}
