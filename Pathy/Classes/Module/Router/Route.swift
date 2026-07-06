import BUDRouterKit
import Foundation

nonisolated struct Route: Sendable {
	private let routePath: String
	let parameters: RouteParameters

	init(path: String, parameters: [String: String]? = nil) {
		self.routePath = path
		self.parameters = parameters ?? [:]
	}
}

// MARK: - Static Routes

nonisolated extension Route {
//	static let main = Route(path: "main")
	static let home = Route(path: "home")
	static let onboarding = Route(path: "onboarding")

	static let supportEmail = Route(path: "settings/supportEmail")
	static let termOfService = Route(path: "settings/termOfService")
	static let privacyPolicy = Route(path: "settings/privacyPolicy")

	static func web(_ url: URL) -> Route {
		Route(path: "system/web", parameters: ["url": url.absoluteString])
	}

	static let setting = Route(path: "system/setting")
}

// MARK: - BUDRoute

nonisolated extension Route: BUDRoute {
	private static func routeURL(
		path: String,
		queryItems: [String: String]? = nil
	) -> URL {
		var components = URLComponents()
		components.scheme = Router.appScheme

		let pathParts = path.split(separator: "/").map(String.init)
		components.host = pathParts.first

		let remainingPathParts = Array(pathParts.dropFirst())
		if !remainingPathParts.isEmpty {
			components.path = "/" + remainingPathParts.joined(separator: "/")
		}

		if let queryItems, !queryItems.isEmpty {
			components.queryItems =
				queryItems
				.sorted(by: { $0.key < $1.key })
				.map { URLQueryItem(name: $0.key, value: $0.value) }
		}

		return components.url ?? .init(filePath: "")
	}

	var url: URL {
		Self.routeURL(path: routePath, queryItems: parameters.isEmpty ? nil : parameters)
	}

	var path: String {
		routePath.hasPrefix("/") ? routePath : "/\(routePath)"
	}
}

// MARK: - Helpers

nonisolated extension Route {
	static func makeRouteURL(path: String, queryItems: [String: String]? = nil)
		-> URL
	{
		return routeURL(path: path, queryItems: queryItems)
	}
}
