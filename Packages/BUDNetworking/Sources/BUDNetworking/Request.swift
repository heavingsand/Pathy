import Foundation

public nonisolated protocol Request {
	var path: String? { get }
	var baseURL: String { get }
	var resourceID: String? { get }
	var body: RequestBody? { get }
	var headers: [String: String]? { get }
	var method: RestAPI.Verb { get }
	var plugins: [any RestAPIPlugin] { get }
}
nonisolated extension Request {
	public var resourceID: String? { nil }
	public var body: RequestBody? { .plain }
	public var headers: [String: String]? { nil }
	public var method: RestAPI.Verb { .get }
	public var plugins: [any RestAPIPlugin] { [] }

	public nonisolated func perform<T: Decodable>() async throws -> T {
		return try await RestAPI(
			baseURL: baseURL,
			path: path ?? "",
			header: headers,
			plugins: plugins
		).perform(self)
	}
	public nonisolated func perform() async throws {
		return try await RestAPI(
			baseURL: baseURL,
			path: path ?? "",
			header: headers,
			plugins: plugins
		).perform(self)
	}
}
