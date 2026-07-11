import Foundation

/// A RestApiEncoder that contains the method used to serialize data from network
public nonisolated protocol RestAPIEncoder {
    func encode<T>(_ value: T) throws -> Data where T : Encodable
}

/// A JSONEncoder extension that conforms to RestApiEncoder
nonisolated extension JSONEncoder: RestAPIEncoder {
}
