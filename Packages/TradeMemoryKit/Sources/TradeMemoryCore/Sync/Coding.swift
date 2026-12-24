import Foundation

enum Coding {
    static func encode<Value: Encodable>(_ value: Value) -> Data {
        do {
            return try JSONEncoder().encode(value)
        } catch {
            // Every stored type is a plain value; only NaN or infinity could fail, and none are stored.
            preconditionFailure("Could not encode \(Value.self): \(error)")
        }
    }

    static func encodeReadable<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    static func decode<Value: Decodable>(_ data: Data) throws -> Value {
        try JSONDecoder().decode(Value.self, from: data)
    }
}
