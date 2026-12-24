import Foundation

public enum MediaError: Error, Equatable, Sendable { case invalidFileName }

public protocol MediaStore: Sendable {
    func save(_ data: Data, kind: MediaRef.Kind, fileExtension: String) async throws -> MediaRef
    /// Moves a finished recording or video into protected storage.
    func adopt(_ source: URL, kind: MediaRef.Kind) async throws -> MediaRef
    func url(for media: MediaRef) async throws -> URL
    func delete(_ media: MediaRef) async throws
    func eraseEverything() async throws
}

/// Keeps photos, video and voice notes in one directory under random names.
public actor FileMediaStore: MediaStore {
    private let directory: URL
    public init(directory: URL) { self.directory = directory }

    public func save(_ data: Data, kind: MediaRef.Kind, fileExtension: String) throws -> MediaRef {
        let media = MediaRef(kind: kind, fileName: "\(UUID().uuidString).\(fileExtension)")
        let target = try preparedURL(media)
        #if os(iOS)
        try data.write(to: target, options: [.atomic, .completeFileProtectionUnlessOpen])
        #else
        try data.write(to: target, options: .atomic)
        #endif
        return media
    }

    public func adopt(_ source: URL, kind: MediaRef.Kind) throws -> MediaRef {
        let media = MediaRef(kind: kind, fileName: "\(UUID().uuidString).\(source.pathExtension)")
        let target = try preparedURL(media)
        try FileManager.default.moveItem(at: source, to: target)
        #if os(iOS)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: target.path)
        #endif
        return media
    }

    public func url(for media: MediaRef) throws -> URL {
        // File names can arrive from a server, so they must never lead outside this directory.
        guard !media.fileName.isEmpty, !media.fileName.contains("/"), !media.fileName.contains("..") else {
            throw MediaError.invalidFileName
        }
        return directory.appendingPathComponent(media.fileName)
    }

    public func delete(_ media: MediaRef) throws {
        let target = try url(for: media)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
    }

    public func eraseEverything() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }

    private func preparedURL(_ media: MediaRef) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try url(for: media)
    }
}
