import Foundation


/// An URLSessionProtocol that contains the method used to request data from network
public nonisolated protocol URLSessionProtocol {
    func data(for request: URLRequest, delegate: URLSessionTaskDelegate?) async throws -> (Data, URLResponse)
}

/// An URLSession extension that conforms to URLSessionProtocol
nonisolated extension URLSession: URLSessionProtocol {
}
