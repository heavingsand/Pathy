//
//  Router.swift
//  Voca
//
//  Created by liujie on 2026/1/9.
//

import BUDRouterKit
import MessageUI
import SwiftUI

@MainActor
final class Router: NSObject {
  nonisolated static let appScheme = "pathy"
  private var router: BUDRouter?
  private weak var scene: UIWindowScene?
  func start(
    in windowScene: UIWindowScene,
    completion: (
      (UIViewController?) -> Void
    )? = nil
  )
    -> UIWindow
  {
    guard router == nil else {
      return UIWindow(windowScene: windowScene)
    }
    self.scene = windowScene
		if #available(iOS 17.0, *) {
			windowScene.traitOverrides.userInterfaceStyle = .dark
		} else {
				// Fallback on earlier versions
		}
    let router = BUDRouter(resolver: .default)
    self.router = router
    // 统一的异步加载 loading / 错误提示由 Router 承接：loading 显示在来源页
    // 所在 window，错误以 toast 呈现（见 Router+Presenter.swift）。
    router.loadingPresenter = self
    router.errorPresenter = self
    registerRoutes()
    registerInterceptors()
		
    let window = router.start(
      in: windowScene,
      url: "\(Self.appScheme)://main",
      completion: completion
    )

    return window
  }

  private func registerInterceptors() {
    guard let router else { return }
    router.register(interceptor: RouteInterceptor())
  }

  private func registerRoutes() {
		guard router != nil else {
			fatalError("Router must be initialized before registering routes.")
		}
		registerOnboardingRoutes()
		registerTabsRoutes()
		registerProfileRoutes()
		registerPaywallRoutes()
		registerActivityRoutes()
		registerMapRoutes()
  }
}

// MARK: - Router + Register

extension Router {

	/// 注册「数据加载 + 控制器构建」分离的路由：`resolver` 异步拉取模型，
	/// `builder` 由模型构建控制器。加载期间的 loading 与失败 toast 由
	/// `BUDRouter` 的 `loadingPresenter` / `errorPresenter`（即 Router 自身）统一处理。
	func register<Model>(
		path: String,
		resolver: @escaping @MainActor (RouteContext) async throws -> Model,
		builder: @escaping @MainActor (Model, RouteContext) async throws -> UIViewController
	) {
		let path = path.hasPrefix("/") ? "\(path)" : "/\(path)"
		router?.register(
			route: "\(Self.appScheme):/\(path)",
			resolver: resolver,
			builder: builder
		)
	}
	typealias RouteFactory = @MainActor (_ route: any BUDRoute, _ ctx: Any?) async -> UIViewController?

	func register(path: String, _ factory: @escaping RouteFactory) {
		let path = path.hasPrefix("/") ? "\(path)" : "/\(path)"
		router?.register(route: "\(Self.appScheme):/\(path)") { context in
			guard let viewController = await factory(context.route, context.userInfo) else {
				// 工厂返回 nil（参数缺失 / 校验失败）→ 抛错交由 Kit 统一处理。
				// errorPresenter 会忽略 BUDRouteError，故良性 nil 不会弹 toast。
				throw BUDRouteError.urlNotFound(context.url.absoluteString)
			}
			return viewController
		}
	}
}

// MARK: - Router+Navigation

extension Router {
	
	
	@discardableResult
	public func open(
		route: Route,
		animated: Bool = true,
		ctx: Any? = nil,
		onDismiss: (@MainActor () -> Void)? = nil
	) async -> UIViewController? {
		await router?.open(
			url: route.url,
			options: RouteOptions(animated: animated, userInfo: ctx),
			onDismiss: onDismiss
		)
	}

	@discardableResult
	public func open(
		url: URL,
		animated: Bool = true,
		ctx: Any? = nil,
		onDismiss: (@MainActor () -> Void)? = nil
	) async -> UIViewController? {
		await router?.open(
			url: url,
			options: RouteOptions(animated: animated, userInfo: ctx),
			onDismiss: onDismiss
		)
	}

	@discardableResult
	public func open(
		urlString: String,
		animated: Bool = true,
		ctx: Any? = nil,
		onDismiss: (@MainActor () -> Void)? = nil
	) async -> UIViewController? {
		await router?.open(
			urlString: urlString,
			options: RouteOptions(animated: animated, userInfo: ctx),
			onDismiss: onDismiss
		)
	}
}

/// 业务路由错误：`localizedDescription` 即 `errorPresenter` 展示的 toast 文案。
struct RouteError: LocalizedError {
	let message: String
	var errorDescription: String? { message }
}

extension Router: MFMailComposeViewControllerDelegate {
  public func mailComposeController(
    _ controller: MFMailComposeViewController,
    didFinishWith _: MFMailComposeResult,
    error: (any Error)?
  ) {
    controller.dismiss(animated: true)
  }
}

extension BUDRoute.RouteParameters: BUDCompatible {}

extension BUDWrapper where Base == BUDRoute.RouteParameters {
  func intValue(for key: String) -> Int? {
    base[key].flatMap({ Int($0) })
  }
  func boolValue(for key: String) -> Bool? {
    base[key].flatMap({
      if $0 == "true" { return true }
      if $0 == "false" { return false }
      if $0 == "1" { return true }
      if $0 == "0" { return false }
      return nil
    })
  }
}


