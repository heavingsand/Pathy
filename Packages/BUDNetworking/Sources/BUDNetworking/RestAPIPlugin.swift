import Foundation

/// A plugin protocol to observe and modify requests and responses.
/// Inspired by Moya's PluginType.
public nonisolated protocol RestAPIPlugin: Sendable {
    /// Called to modify a request before sending. Return a new URLRequest.
    func prepare(_ request: URLRequest, target: Request) -> URLRequest
    /// Called immediately before a request is sent over the network (or stubbed).
    func willSend(_ request: URLRequest, target: Request)
    /// Called after a response has been received, but before completion handlers run.
    func didReceive(
        _ result: Result<(Data, URLResponse), Error>,
        target: Request
    )
    /// Called to modify a result before completion. You can transform success data/response or map errors.
    func process(_ result: Result<(Data, URLResponse), Error>, target: Request)
        -> Result<(Data, URLResponse), Error>
}


/// Default no-op implementations
public nonisolated extension RestAPIPlugin {
    func prepare(_ request: URLRequest, target: Request) -> URLRequest { request }
    func willSend(_ request: URLRequest, target: Request) {}
    func didReceive(_ result: Result<(Data, URLResponse), Error>, target: Request) {}
    func process(_ result: Result<(Data, URLResponse), Error>, target: Request) -> Result<(Data, URLResponse), Error> { result }
}
