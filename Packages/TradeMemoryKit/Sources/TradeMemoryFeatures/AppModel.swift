import Foundation
import Observation
import TradeMemoryCore

/// Everything the app needs from the outside world. Swap these to move from mock data to a real server.
public struct AppDependencies: Sendable {
    public let auth: any AuthService
    public let vault: any SessionVault
    public let store: any RecordStore
    public let media: any MediaStore
    public let server: any KnowledgeServer
    public let analytics: any AnalyticsClient
    public let now: @Sendable () -> Date

    public init(
        auth: any AuthService, vault: any SessionVault, store: any RecordStore, media: any MediaStore,
        server: any KnowledgeServer, analytics: any AnalyticsClient = DisabledAnalytics(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.auth = auth
        self.vault = vault
        self.store = store
        self.media = media
        self.server = server
        self.analytics = analytics
        self.now = now
    }
}

/// What a screen needs once someone is signed in.
@MainActor
public struct Workspace {
    public let repository: KnowledgeRepository
    public let media: any MediaStore
    public let analytics: any AnalyticsClient
    public let now: @Sendable () -> Date

    /// Sends new work without making the caller wait. Failures stay in the outbox.
    func syncSoon() {
        let repository = repository
        Task { await repository.sync() }
    }
}

@MainActor
@Observable
public final class AppModel {
    public enum Phase {
        case launching
        case signedOut
        case onboarding(Workspace)
        case ready(Workspace)
        /// Local storage could not be opened. Nothing is deleted without the user's say.
        case storageFailed
    }

    public private(set) var phase: Phase = .launching
    public let dependencies: AppDependencies
    private var session: Session?

    public init(dependencies: AppDependencies) { self.dependencies = dependencies }

    public func start() async {
        do {
            if let session = try await dependencies.vault.load() {
                try await open(session)
            } else {
                phase = .signedOut
            }
        } catch {
            phase = .storageFailed
        }
    }

    public func signedIn(_ session: Session) async {
        do {
            try await dependencies.vault.save(session)
            try await open(session)
        } catch {
            phase = .storageFailed
        }
    }

    private func open(_ session: Session) async throws {
        let repository = KnowledgeRepository(
            store: dependencies.store, server: dependencies.server, session: session, now: dependencies.now)
        try await repository.load()
        self.session = session
        let workspace = Workspace(
            repository: repository, media: dependencies.media, analytics: dependencies.analytics, now: dependencies.now)
        // A returning technician with no signal goes straight to their downloaded cards.
        if await repository.me() == nil { await repository.sync() }
        phase = await repository.me() == nil ? .onboarding(workspace) : .ready(workspace)
        workspace.syncSoon()
    }

    public func finishOnboarding() {
        guard case .onboarding(let workspace) = phase else { return }
        dependencies.analytics.record(.onboardingCompleted)
        phase = .ready(workspace)
        workspace.syncSoon()
    }

    /// Work that would be lost by signing out now.
    public func unsentWorkCount() async -> Int {
        guard case .ready(let workspace) = phase else { return 0 }
        let status = await workspace.repository.syncStatus()
        return status.waiting + status.rejected.count + status.conflicts.count
    }

    public func signOut() async throws {
        if let session { await dependencies.auth.signOut(session) }
        try await eraseDevice()
    }

    /// The server deletes first. If that fails, local data is kept so the user can try again.
    public func deleteAccount() async throws {
        guard let session else { return }
        try await dependencies.auth.deleteAccount(session)
        try await eraseDevice()
    }

    private func eraseDevice() async throws {
        if case .ready(let workspace) = phase { try await workspace.repository.eraseLocalData() }
        try await dependencies.media.eraseEverything()
        try await dependencies.vault.clear()
        session = nil
        phase = .signedOut
    }
}
