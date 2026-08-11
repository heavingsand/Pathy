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
	static let main = Route(path: "main")
	static let home = Route(path: "home")
	
	static let landing = Route(path: "landing")
	static let onboarding = Route(path: "onboarding")
	static let tryForFree = Route(path: "onboarding/tryForFree")
	static let trialReminder = Route(path: "onboarding/trialReminder")
	
	static let supportEmail = Route(path: "profile/supportEmail")
	static let termOfService = Route(path: "profile/termOfService")
	static let privacyPolicy = Route(path: "profile/privacyPolicy")

	static let paywall = Route(path: "paywall")

	/// 付费墙
	/// - Parameters:
	///   - closable: 是否显示关闭按钮
	///   - root: true 时以根控制器切换。routeTransitionStyle 是 BUDRouterKit
	///     内置参数，在工厂设置转场之后应用，可覆盖注册处的全屏弹出
	static func paywall(closable: Bool, root: Bool = false) -> Route {
		var parameters = ["closable": closable ? "true" : "false"]
		if root {
			parameters["routeTransitionStyle"] = "root"
		}
		return Route(path: "paywall", parameters: parameters)
	}

	/// 记录轨迹的地图页（全屏 present）
	static let map = Route(path: "activity/map")

	/// 达人包模拟行程生成表单页
	static let generateActivity = Route(path: "activity/generate")

	/// 搜索位置页（生成行程选起点/终点），选中回调通过 ctx 传 `(SearchPlace) -> Void`
	static let searchPlace = Route(path: "activity/searchPlace")

	/// 活动详情，id 为服务端 activityId
	static func activityDetail(
		id: String,
		automaticallyPresentsShare: Bool = false
	) -> Route {
		Route(
			path: "activity/detail",
			parameters: [
				"id": id,
				"automaticallyPresentsShare": automaticallyPresentsShare ? "true" : "false",
			]
		)
	}

	/// 轨迹回放页，id 为服务端 activityId
	static func activityPlayback(id: String) -> Route {
		Route(path: "activity/playback", parameters: ["id": id])
	}

	/// 足迹视频·选择行程页
	static let selectTrips = Route(path: "map/selectTrips")

	/// 足迹视频·内容编辑页，ctx 传 `EditVideoContentContext`（勾选行程 + 取消勾选回调）
	static let videoEditContent = Route(path: "map/videoEditContent")

	/// 足迹视频·生成中页，ctx 可传 `CreatingVideoViewController.Context`（来源 + 任务 id，默认新建流程）
	static let videoCreating = Route(path: "map/videoCreating")

	/// 足迹视频·播放器页，ctx 传 `TripVideoRecord`
	static let videoPlayer = Route(path: "map/videoPlayer")

	/// 足迹视频·生成历史页
	static let videoHistory = Route(path: "map/videoHistory")

	static let systemSetting = Route(path: "system/setting")

	static func web(_ url: URL) -> Route {
		Route(path: "system/web", parameters: ["url": url.absoluteString])
	}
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
