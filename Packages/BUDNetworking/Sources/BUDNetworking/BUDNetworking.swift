import Foundation

/// A class that provides easy REST requests with generics resources.
nonisolated open class RestAPI {

    /// An enum that contains all the error cases that RestApi suposes to throws.
    public nonisolated enum RestApiError: Error {
        case invalidUrl(String)
        case httpCode(Int, Data)
    }

    /// An enum that contains all the verbs supported by RestApi.
		public nonisolated enum Verb: String {
        case get = "GET"
        case post = "POST"
        case put = "PUT"
        case patch = "PATCH"
        case delete = "DELETE"
    }

    /// A string that will be concatenated with path, and will be used in every request, unless url parameter passed by the function is not nil.
    public private(set) var baseURL: String
    /// A string that will be concatenated with baseUrl, and will be used in every request, unless path parameter passed by the function is not nil.
    public private(set) var path: String
    /// A dictionary that holds the header that will be used in every request.
    public private(set) var header: [String: String]
    /// Plugins that observe/modify requests and responses.
    public private(set) var plugins: [RestAPIPlugin]
    /// A URLSession that will request data.
    private let urlSession: URLSessionProtocol
    /// A Encoder that will serialize your data.
    private let encoder: RestAPIEncoder
    /// A Decoder that will deserialize your data.
    private let decoder: RestAPIDecoder

    /// An init that is used to instanciate RestApi objects.
    /// - Parameters:
    ///   - baseURL: A string that will be concatenated with path, and will be used in every request, unless url parameter passed by the function is not nil.
    ///   - path: A string that will be concatenated with baseUrl, and will be used in every request, unless path parameter passed by the function is not nil.
    ///   - header: A dictionary that holds the header that will be used in every request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public init(
        baseURL: String = "",
        path: String = "",
        header: [String: String]? = nil,
        urlSession: URLSessionProtocol = URLSession.shared,
        encoder: RestAPIEncoder = JSONEncoder(),
        decoder: RestAPIDecoder = JSONDecoder(),
        plugins: [RestAPIPlugin] = []
    ) {
        self.baseURL = baseURL
        self.path = path
        self.header =
            header ?? [
                "Content-Type": "application/json; charset=utf-8",
                "Accept": "application/json; charset=utf-8",
            ]
        self.urlSession = urlSession
        self.encoder = encoder
        self.decoder = decoder
        self.plugins = plugins
    }

    // MARK: - GET

    /// A function that do an asynchronous throwable get request, accepts an resourceID parameter and returns an object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    /// - Returns: An object of resource type.
    public func get<T: Decodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        header: [String: String]? = nil
    ) async throws -> T {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        let urlRequest = try buildUrlRequest(
            url: url,
            verb: .get,
            header: header
        )
        let data = try await data(for: urlRequest)
        return try decoder.decode(T.self, from: data)
    }

    // MARK: - POST

    /// A function that do an asynchronous throwable post request, accepts an resource parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - resource: An optional object that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    /// - Returns: An optional object of resource type.
    public func post<T: Decodable, U: Encodable>(
        url: String? = nil,
        path: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        resource: U? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .post,
            header: header
        )
        if let resource = resource {
            urlRequest.httpBody = try encoder.encode(resource)
        }
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable post request, accepts an resource parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - resource: An optional object that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func post<T: Encodable>(
        url: String? = nil,
        path: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        resource: T? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .post,
            header: header
        )
        if let resource = resource {
            urlRequest.httpBody = try encoder.encode(resource)
        }
        let _ = try await data(for: urlRequest)
    }

    /// A function that do an asynchronous throwable post request, accepts an resource parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - payload: An optional dictionary that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    /// - Returns: An optional object of resource type.
    public func post<T: Decodable>(
        url: String? = nil,
        path: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        payload: [String: Any]? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .post,
            header: header
        )
        if let payload = payload {
            urlRequest.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        }
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable post request, accepts an resource parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - payload: An optional dictionary that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func post(
        url: String? = nil,
        path: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        payload: [String: Any]? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .post,
            header: header
        )
        if let payload = payload {
            urlRequest.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        }
        let _ = try await data(for: urlRequest)
    }

    // MARK: - PUT

    /// A function that do an asynchronous throwable put request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - resource: An optional object that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    /// - Returns: An optional object of resource type.
    public func put<T: Decodable, U: Encodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        resource: U? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .put,
            header: header
        )
        if let resource = resource {
            urlRequest.httpBody = try encoder.encode(resource)
        }
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable put request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - resource: An optional object that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func put<T: Encodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        resource: T? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .put,
            header: header
        )
        if let resource = resource {
            urlRequest.httpBody = try encoder.encode(resource)
        }
        let _ = try await data(for: urlRequest)
    }

    /// A function that do an asynchronous throwable put request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - payload: An optional dictionary that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    /// - Returns: An optional object of resource type.
    public func put<T: Decodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        payload: [String: Any]? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .put,
            header: header
        )
        if let payload = payload {
            urlRequest.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        }
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable put request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - payload: An optional dictionary that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func put(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        payload: [String: Any]? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .put,
            header: header
        )
        if let payload = payload {
            urlRequest.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        }
        let _ = try await data(for: urlRequest)
    }

    // MARK: - PATCH

    /// A function that do an asynchronous throwable patch request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - resource: An optional object that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    ///   - Returns: An optional object of resource type.
    public func patch<T: Decodable, U: Encodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        resource: U? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .patch,
            header: header
        )
        if let resource = resource {
            urlRequest.httpBody = try encoder.encode(resource)
        }
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable patch request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - resource: An optional object that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func patch<T: Encodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        resource: T? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .patch,
            header: header
        )
        if let resource = resource {
            urlRequest.httpBody = try encoder.encode(resource)
        }
        let _ = try await data(for: urlRequest)
    }

    /// A function that do an asynchronous throwable patch request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - payload: An optional dictionary that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    /// - Returns: An optional object of resource type.
    public func patch<T: Decodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        payload: [String: Any]? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .patch,
            header: header
        )
        if let payload = payload {
            urlRequest.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        }
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable patch request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - payload: An optional dictionary that will be used in body request.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func patch(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        payload: [String: Any]? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: .patch,
            header: header
        )
        if let payload = payload {
            urlRequest.httpBody = try JSONSerialization.data(
                withJSONObject: payload
            )
        }
        let _ = try await data(for: urlRequest)
    }

    // MARK: - DELETE

    /// A function that do an asynchronous throwable delete request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    ///   - Returns: An optional object of resource type.
    public func delete<T: Decodable>(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        header: [String: String]? = nil
    ) async throws -> T? {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        let urlRequest = try buildUrlRequest(
            url: url,
            verb: .delete,
            header: header
        )
        let data = try await data(for: urlRequest)
        return try? decoder.decode(T.self, from: data)
    }

    /// A function that do an asynchronous throwable delete request, accepts an resourceID parameter and returns an optional object.
    /// - Parameters:
    ///   - url: An optional string that will be concatenated with path, and will be used in the request url. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be concatenated with url, and will be used in the request url. If it's nil then self.path will be used.
    ///   - resourceID: An optional string that will be used in the request url unless it's not nil.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - params: An optional dictionary of query parameters that will be used in the request url.
    ///   - header: A dictionary that will be apprend to self.header dictionary and will be used as header in the request.
    ///   - debug: A boolean flag that will print debug logs if true.
    public func delete(
        url: String? = nil,
        path: String? = nil,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil,
        header: [String: String]? = nil
    ) async throws {
        let url = try buildUrl(
            url: url,
            path: path,
            resourceID: resourceID,
            suffix: suffix,
            params: params
        )
        let urlRequest = try buildUrlRequest(
            url: url,
            verb: .delete,
            header: header
        )
        let _ = try await data(for: urlRequest)
    }

    // MARK: - Plugins helpers

    private func prepare(_ request: URLRequest, for target: Request)
        -> URLRequest
    {
        plugins.reduce(request) { partial, plugin in
            plugin.prepare(partial, target: target)
        }
    }

    private func willSend(_ request: URLRequest, to target: Request) {
        plugins.forEach { $0.willSend(request, target: target) }
    }

    private func didReceive(
        _ result: Result<(Data, URLResponse), Error>,
        for target: Request
    ) {
        plugins.forEach { $0.didReceive(result, target: target) }
    }

    private func process(
        _ result: Result<(Data, URLResponse), Error>,
        for target: Request
    ) -> Result<(Data, URLResponse), Error> {
        plugins.reduce(result) { partial, plugin in
            plugin.process(partial, target: target)
        }
    }

    // MARK: - REQUEST (Target-based + Plugins)

    /// 通过 Request 发送网络请求，支持插件拦截，并解码返回体。
    /// - Parameters:
    ///   - target: 目标请求对象，实现 Request 协议。将使用 `target.method` 作为 HTTP 方法。
    ///   - suffix: 附加到 URL 的后缀（可选）。
    ///   - params: 额外的查询参数，将与 `target.body` 的 `.params` 合并。
    ///   - header: 额外的头，将与 `target.headers` 合并。
    /// - Returns: 解码后的模型对象。
    public func perform<T: Decodable>(
        _ target: Request,
        suffix: String? = nil,
        params: [String: String]? = nil,
        header: [String: String]? = nil
    ) async throws -> T {
        // Merge query params: external params + body.params
        var mergedParams: [String: String] = params ?? [:]
        if case .params(let p) = target.body, let p {
            for (k, v) in p { mergedParams[k] = v }
        }
        let finalParams = mergedParams.isEmpty ? nil : mergedParams

        // Build URL
        let url = try buildUrl(
            url: target.baseURL,
            path: target.path,
            resourceID: target.resourceID,
            suffix: suffix,
            params: finalParams
        )

        // Merge headers: global -> target.headers -> header
        var mergedHeaders: [String: String] = header ?? [:]
        if let targetHeaders = target.headers {
            for (k, v) in targetHeaders { mergedHeaders[k] = v }
        }

        // Build URLRequest
        var urlRequest = try buildUrlRequest(
            url: url,
            verb: target.method,
            header: mergedHeaders.isEmpty ? nil : mergedHeaders
        )

        // Body
        if let body = target.body {
            switch body {
            case .payload(let payload):
                if let payload {
                    urlRequest.httpBody = try JSONSerialization.data(
                        withJSONObject: payload
                    )
                }
            case .data(let data):
                urlRequest.httpBody = data
            case .plain, .params:
                // `.params` 已经合并到 query；`plain` 无 body
                break
            }
        }

        // Plugins prepare
        urlRequest = prepare(urlRequest, for: target)

        if urlRequest.value(forHTTPHeaderField: "Content-Type") == nil {
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        
        // Load
        let (data, _) = try await data(for: urlRequest, target: target)
			
			return try decoder.decode(Res.self, from: data).data
    }

    /// 通过 Request 发送网络请求（不解码返回体），支持插件拦截。无返回值。
    public func perform(
        _ target: Request,
        suffix: String? = nil,
        params: [String: String]? = nil,
        header: [String: String]? = nil
    ) async throws {
        var mergedParams: [String: String] = params ?? [:]
        if case .params(let p) = target.body, let p {
            for (k, v) in p { mergedParams[k] = v }
        }
        let finalParams = mergedParams.isEmpty ? nil : mergedParams

        let url = try buildUrl(
            url: target.baseURL,
            path: target.path,
            resourceID: target.resourceID,
            suffix: suffix,
            params: finalParams
        )

        var mergedHeaders: [String: String] = header ?? [:]
        if let targetHeaders = target.headers {
            for (k, v) in targetHeaders { mergedHeaders[k] = v }
        }

        var urlRequest = try buildUrlRequest(
            url: url,
            verb: target.method,
            header: mergedHeaders.isEmpty ? nil : mergedHeaders
        )

        if let body = target.body {
            switch body {
            case .payload(let payload):
                if let payload {
                    urlRequest.httpBody = try JSONSerialization.data(
                        withJSONObject: payload
                    )
                }
            case .data(let data):
                urlRequest.httpBody = data
            case .plain, .params:
                break
            }
        }

        urlRequest = prepare(urlRequest, for: target)
        _ = try await data(for: urlRequest, target: target)
    }

    // MARK: - COMMON

    /// A function that concatenates the string paramaters and returns an URL.
    /// - Parameters:
    ///   - url: An optional string that will be used as the first part of URL. If it's nil then self.baseUrl will be used.
    ///   - path: An optional string that will be used as the second part of URL. If it's nil then self.path will be used.
    ///   - suffix: An optional string that will be concatenated with url and path.
    ///   - resourceID: An optional string that will be used as the third part of URL unless it isn't nil.
    /// - Returns: An URL.
    private func buildUrl(
        url: String?,
        path: String?,
        resourceID: String? = nil,
        suffix: String? = nil,
        params: [String: String]? = nil
    ) throws -> URL {
        var urlString = "\(url ?? self.baseURL)"
        urlString = (urlString as NSString).appendingPathComponent(path ?? self.path)
        if let resourceID = resourceID {
            urlString += "/\(resourceID)"
        }
        if let suffix = suffix {
            urlString += suffix
        }
			let finalURL = urlString.hasPrefix("http") ? urlString : "https://"+urlString
        guard var urlComponents = URLComponents(string: finalURL) else {
            throw RestApiError.invalidUrl(urlString)
        }
        if let params = params {
            urlComponents.queryItems = params.map {
                URLQueryItem(name: $0.key, value: $0.value)
            }
        }
        guard let url = urlComponents.url else {
            throw RestApiError.invalidUrl(urlString)
        }
        return url
    }

    /// A function that receive the components parameters and builds an URLRequest with them.
    /// - Parameters:
    ///   - url: An URL.
    ///   - verb: An HTTP Verb.
    ///   - header: A dictionary that represents the header.
    /// - Returns: An URLRequest
    private func buildUrlRequest(
        url: URL,
        verb: Verb,
        header: [String: String]?
    ) throws -> URLRequest {
        var urlRequest = URLRequest(url: url)
        self.header.forEach { (key, value) in
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        header?.forEach { (key, value) in
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        urlRequest.httpMethod = verb.rawValue
        return urlRequest
    }

    private func data(for urlRequest: URLRequest) async throws -> Data {
        let (data, _) = try await data(for: urlRequest, target: nil)
        return data
    }

    /// Plugin-aware data loader that can notify/transform via plugins when a Request target is provided.
    private func data(
        for urlRequest: URLRequest,
        target: Request?
    ) async throws -> (Data, URLResponse) {

        if let target = target {
            willSend(urlRequest, to: target)
        }

        do {
            let (data, response) = try await urlSession.data(
                for: urlRequest,
                delegate: nil
            )

            if let target = target {
                let initial: Result<(Data, URLResponse), Error> = .success(
                    (data, response)
                )
                didReceive(initial, for: target)
                let processed = process(initial, for: target)
                switch processed {
                case .success(let (pdata, presponse)):
                    if let statusCode = (presponse as? HTTPURLResponse)?
                        .statusCode, statusCode >= 400
                    {
                        throw RestApiError.httpCode(statusCode, pdata)
                    }
                    return (pdata, presponse)
                case .failure(let error):
                    throw error
                }
            } else {
                let responseStatusCode = (response as? HTTPURLResponse)?
                    .statusCode
                if let responseStatusCode, responseStatusCode >= 400 {
                    throw RestApiError.httpCode(responseStatusCode, data)
                }
                return (data, response)
            }
        } catch {
            if let target = target {
                let failure: Result<(Data, URLResponse), Error> = .failure(
                    error
                )
                didReceive(failure, for: target)
                let processed = process(failure, for: target)
                switch processed {
                case .success(let (pdata, presponse)):
                    if let statusCode = (presponse as? HTTPURLResponse)?
                        .statusCode, statusCode >= 400
                    {
                        throw RestApiError.httpCode(statusCode, pdata)
                    }
                    return (pdata, presponse)
                case .failure(let perr):
                    throw perr
                }
            }
            throw error
        }
    }
}

struct Res<T: Decodable>: Decodable {
	let data: T
}
