import Foundation
import SwiftData
import TradeMemoryCore

/// One row per domain record. The payload is the record's JSON, so the domain model stays free of SwiftData
/// and a new optional field needs no database migration.
@Model
final class RecordRow {
    #Unique<RecordRow>([\.kind, \.key])
    var kind: String
    var key: String
    var payload: Data

    init(kind: String, key: String, payload: Data) {
        self.kind = kind
        self.key = key
        self.payload = payload
    }
}

@ModelActor
actor SwiftDataRecordStore: RecordStore {
    static func open(at url: URL) throws -> SwiftDataRecordStore {
        let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
        return SwiftDataRecordStore(modelContainer: try ModelContainer(for: RecordRow.self, configurations: configuration))
    }

    func loadAll() throws -> [StoredRecord] {
        // An unknown kind was written by a newer version. Leave it alone rather than fail.
        try modelContext.fetch(FetchDescriptor<RecordRow>()).compactMap { row in
            StoredRecord.Kind(rawValue: row.kind).map { StoredRecord(kind: $0, key: row.key, payload: row.payload) }
        }
    }

    func commit(upserts: [StoredRecord], deletes: [RecordKey]) throws {
        do {
            for item in deletes {
                if let row = try row(item.kind, item.key) { modelContext.delete(row) }
            }
            for item in upserts {
                if let row = try row(item.kind, item.key) {
                    if row.payload != item.payload { row.payload = item.payload }
                } else {
                    modelContext.insert(RecordRow(kind: item.kind.rawValue, key: item.key, payload: item.payload))
                }
            }
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    func eraseEverything() throws {
        for row in try modelContext.fetch(FetchDescriptor<RecordRow>()) { modelContext.delete(row) }
        try modelContext.save()
    }

    private func row(_ kind: StoredRecord.Kind, _ key: String) throws -> RecordRow? {
        let kindName = kind.rawValue
        var request = FetchDescriptor<RecordRow>(predicate: #Predicate { $0.kind == kindName && $0.key == key })
        request.fetchLimit = 1
        return try modelContext.fetch(request).first
    }
}
