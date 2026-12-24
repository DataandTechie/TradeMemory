import Foundation
import TradeMemoryCore
import TradeMemoryFeatures

/// The only place that decides which implementations the app uses.
enum CompositionRoot {
    @MainActor
    static func makeDependencies() throws -> AppDependencies {
        #if DEBUG
        let folder = try ProtectedFolder.url(named: "Development")
        if ProcessInfo.processInfo.arguments.contains("-resetForUITests") {
            try FileManager.default.removeItem(at: folder)
            return try makeMockDependencies(in: ProtectedFolder.url(named: "Development"), vault: InMemorySessionVault())
        }
        return try makeMockDependencies(in: folder, vault: KeychainSessionVault())
        #else
        // Deliberate: the mock sign-in accepts a fixed code, so it must never ship.
        #error("Connect a real AuthService and KnowledgeServer here before making a release build.")
        #endif
    }

    #if DEBUG
    @MainActor
    private static func makeMockDependencies(in folder: URL, vault: any SessionVault) throws -> AppDependencies {
        AppDependencies(
            auth: MockAuthService(userID: SampleData.currentUserID), vault: vault,
            store: try SwiftDataRecordStore.open(at: folder.appendingPathComponent("records.store")),
            media: FileMediaStore(directory: folder.appendingPathComponent("Media")),
            server: MockServer(
                data: SampleData.snapshot(now: Date()), file: folder.appendingPathComponent("mock-server.json")))
    }
    #endif
}

enum ProtectedFolder {
    /// Kept out of device backups and encrypted until the first unlock after a restart.
    static func url(named name: String) throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var folder = support.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder
    }
}
