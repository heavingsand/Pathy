import Foundation

// MARK: - Debug Logging Plugin (Moya-like formatting)

/// A plugin that prints request/response logs similar to the provided Moya format.
/// Active only under DEBUG/RC.
public struct RestAPIDebugLogger: RestAPIPlugin {
    // Thread-safe store for request id and start time, keyed by "METHOD URL"
    private static let queue = DispatchQueue(label: "RestAPIDebugLogger.lock")
    nonisolated(unsafe) private static var pendings:
        [String: (id: String, start: TimeInterval)] = [:]

    public init() {}

    // MARK: - RestAPIPlugin
    public func prepare(_ request: URLRequest, target: Request) -> URLRequest {
        var request = request
        #if DEBUG || RC
            // Attach a short id and start time to correlate logs and compute duration
            let reqId = String(UUID().uuidString.prefix(8))
            let start = Date().timeIntervalSince1970
            request.setValue(reqId, forHTTPHeaderField: "X-Debug-Request-Id")
            request.setValue(
                String(start),
                forHTTPHeaderField: "X-Debug-Request-Start"
            )

            let method = (request.httpMethod ?? target.method.rawValue)
                .uppercased()
            let urlString =
                request.url?.absoluteString
                ?? "\(target.baseURL)/\(target.path ?? "")"

            var paramsString = "<none>"
        var bodyString = "<none>"
            if case .params(let p) = target.body, let p, !p.isEmpty {
                paramsString =
                    Self.prettyJSONString(fromJSONObject: p) ?? "\(p)"
            }
        if case .payload(let p) = target.body, let p, !p.isEmpty {
            bodyString =
                    Self.prettyJSONString(fromJSONObject: p) ?? "\(p)"
            }

            let headersString = Self.prettyHeaders(request.allHTTPHeaderFields)

            let lines = [
                "──────────── REQUEST ────────────",
                "• id: \(reqId)",
                "• time: \(Self.nowString())",
                "• \(method) \(urlString)",
                "• headers: \(headersString)",
                "• parameters: \(paramsString)",
                "• body: \(bodyString)",
                "────────────────────────────────",
            ]
            print(lines.joined(separator: "\n"))

            // Record for duration
            let key = Self.makeKey(method: method, url: request.url)
            Self.queue.sync { Self.pendings[key] = (id: reqId, start: start) }
        #endif
        return request
    }

    public func willSend(_ request: URLRequest, target: Request) {
        #if DEBUG || RC
            // Ensure we have a record even if prepare isn't called in some flows
            let method = (request.httpMethod ?? target.method.rawValue)
                .uppercased()
            let key = Self.makeKey(method: method, url: request.url)
            var has = false
            Self.queue.sync { has = Self.pendings[key] != nil }
            if !has {
                let reqId = String(UUID().uuidString.prefix(8))
                let start = Date().timeIntervalSince1970
                Self.queue.sync {
                    Self.pendings[key] = (id: reqId, start: start)
                }
            }
        #endif
    }

    public func didReceive(
        _ result: Result<(Data, URLResponse), Error>,
        target: Request
    ) {
        #if DEBUG || RC
            switch result {
            case .success(let (data, response)):
                let http = response as? HTTPURLResponse
                let statusCode = http?.statusCode ?? -1
                let statusLine: String =
                    statusCode >= 0
                    ? "\(statusCode) \(HTTPURLResponse.localizedString(forStatusCode: statusCode))"
                    : "n/a"
                let url = http?.url
                let urlString =
                    url?.absoluteString
                    ?? "\(target.baseURL)/\(target.path ?? "")"
                let headersString = Self.prettyHeaders(http?.allHeaderFields)

                let bodyString =
                    Self.prettyJSONString(fromData: data)
                    ?? (String(data: data, encoding: .utf8)?.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty == false
                        ? String(data: data, encoding: .utf8)!
                        : "<empty>")

                let key = Self.makeKey(
                    method: target.method.rawValue.uppercased(),
                    url: url
                )
                let (reqId, durationStr): (String, String) = Self.queue.sync {
                    defer { Self.pendings.removeValue(forKey: key) }
                    if let info = Self.pendings[key] {
                        let duration = Date().timeIntervalSince1970 - info.start
                        return (info.id, String(format: "%.3fs", duration))
                    } else {
                        return ("-", "n/a")
                    }
                }

                let lines = [
                    "──────────── RESPONSE ────────────",
                    "• id: \(reqId)  • duration: \(durationStr)",
                    "• \(statusLine)",
                    "• url: \(urlString)",
                    "• headers: \(headersString)",
                    "• body:",
                    bodyString,
                    "────────────────────────────────",
                ]
                print(lines.joined(separator: "\n"))

            case .failure(let error):
                // We may not have a response here; fall back to target info
                let urlString = "\(target.baseURL)/\(target.path ?? "")"
                let key = Self.makeKey(
                    method: target.method.rawValue.uppercased(),
                    url: URL(string: urlString)
                )
                let reqId: String = Self.queue.sync {
                    defer { Self.pendings.removeValue(forKey: key) }
                    return Self.pendings[key]?.id ?? "-"
                }
                let statusLine = "n/a"
                let errorBody = "<empty>"

                let lines = [
                    "──────────── RESPONSE (ERROR) ────────────",
                    "• id: \(reqId)",
                    "• url: \(urlString)",
                    "• status: \(statusLine)",
                    "• error: \(error)",
                    "• body:",
                    errorBody,
                    "────────────────────────────────",
                ]
                print(lines.joined(separator: "\n"))
            }
        #endif
    }

    public func process(
        _ result: Result<(Data, URLResponse), Error>,
        target: Request
    ) -> Result<(Data, URLResponse), Error> {
        // No transform; just pass through
        return result
    }

    // MARK: - Helpers
    private static let logDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return df
    }()

    private static func nowString() -> String {
        return logDateFormatter.string(from: Date())
    }

    private static func prettyJSONString(fromData data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        do {
            let obj = try JSONSerialization.jsonObject(with: data, options: [])
            return prettyJSONString(fromJSONObject: obj)
        } catch {
            return nil
        }
    }

    private static func prettyJSONString(fromJSONObject obj: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(obj) else { return nil }
        do {
            let data = try JSONSerialization.data(
                withJSONObject: obj,
                options: [.prettyPrinted, .sortedKeys]
            )
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private static func prettyHeaders(_ headers: [AnyHashable: Any]?) -> String
    {
        guard let headers else { return "<none>" }
        var dict: [String: Any] = [:]
        for (k, v) in headers { dict[String(describing: k)] = v }
        return prettyJSONString(fromJSONObject: dict) ?? "\(dict)"
    }

    private static func makeKey(method: String?, url: URL?) -> String {
        let m = (method ?? "GET").uppercased()
        let u = url?.absoluteString ?? "-"
        return "\(m) \(u)"
    }
}
