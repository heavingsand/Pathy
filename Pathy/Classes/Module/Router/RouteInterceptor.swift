//
//  RouteInterceptor.swift
//  Voca
//
//  Created by liujie on 2026/1/13.
//

import BUDRouterKit
import Defaults
import MessageUI
import QuickLayout
import UIKit

class RouteInterceptor: BUDRouteInterceptor {
	func intercept(_ route: any BUDRoute, in router: BUDRouter) async -> (
		any BUDRoute
	)? {
		let url = route.url
		if url.scheme == "https" || url.scheme == "http" {
			await UIApplication.shared.open(route.url)
			return nil
		}

		let host = url.host() ?? ""
		guard url.scheme == Router.appScheme else {
			return route
		}
		let path = "\(host)\(url.path())"
		switch host {
		/// `system/**`/ `paywall`不拦截
		case "system", "paywall": return route
		default: break
		}
		switch path {
		/// 新手引导+不需要登录的不拦截
		case "onboarding", "landing", "onboarding/trialReminder",
			"onboarding/tryForFree",
			"settings/privacyPolicy", "settings/termOfService":
			// 新手引导/协议页直接不处理
			return route
		default: break
		}

		if Defaults[.hasCompletedOnboarding] {
			// 走完新手流程的冷启动：当前未订阅则卡付费墙。
			// closable 复用规则：购买过的可关闭，从未购买过的须订阅成功才放行
			if isColdStart(),
				await !SubscriptionManager.shared.refreshSubscriptionStatus()
			{
				await showPaywall(in: router, closable: Defaults[.hasSubscribed])
			}
			return route
		}
		// 进入落地页
		await showOnboarding(in: router)
		await router.navigate(to: route)
		return nil
	}

	private func showOnboarding(in router: BUDRouter) async {
		await withCheckedContinuation { cont in
			Task { @MainActor in
				// 进入新手引导页
				let completionHandler: () -> Void = {
					cont.resume(returning: ())
				}
				if await router.navigate(
					to: Route.landing,
					ctx: completionHandler
				) != nil {
					return
				}
				cont.resume(returning: ())
			}
		}
	}

	private func showPaywall(in router: BUDRouter, closable: Bool = true) async {
		await withCheckedContinuation { cont in
			Task { @MainActor in
				// 进入付费墙
				let completionHandler: () -> Void = {
					cont.resume(returning: ())
				}
				if await router.navigate(
					to: Route.paywall(closable: closable),
					ctx: completionHandler
				) != nil {
					return
				}
				// 冷启动时 window 还没有根控制器，present 无处可挂（navigate 返回 nil），
				// 降级为 root 转场展示
				if await router.navigate(
					to: Route.paywall(closable: closable, root: true),
					ctx: completionHandler
				) != nil {
					return
				}
				cont.resume(returning: ())
			}
		}
	}

	/// 冷启动首跳：所有 window 都还没安装根控制器
	@MainActor
	private func isColdStart() -> Bool {
		!UIApplication.shared.connectedScenes
			.compactMap { $0 as? UIWindowScene }
			.flatMap(\.windows)
			.contains { $0.rootViewController != nil }
	}
}

nonisolated extension Defaults.Keys {
	static let hasSubscribed = Key<Bool>("hasSubscribed", default: false)
	static let hasCompletedOnboarding = Key<Bool>(
		"hasCompletedOnboarding",
		default: false
	)
}
