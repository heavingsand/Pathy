import Foundation

/// A RestApiDecoder that contains the method used to deserialize data to network
nonisolated public protocol RestAPIDecoder {
    func decode<T>(_ type: T.Type, from data: Data) throws -> T where T : Decodable
}

/// A JSONDecoder extension that conforms to RestApiDecoder
nonisolated extension JSONDecoder: RestAPIDecoder {
}
