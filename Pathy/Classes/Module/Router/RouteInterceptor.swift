//
//  RouteInterceptor.swift
//  Voca
//
//  Created by liujie on 2026/1/13.
//

import BUDRouterKit
import UIKit
import MessageUI
import QuickLayout

class RouteInterceptor: BUDRouteInterceptor {
	func intercept(_ route: any BUDRoute, in router: BUDRouter) async -> (any BUDRoute)? {
		let url = route.url
		if url.scheme == "https" || url.scheme == "http" {
			await UIApplication.shared.open(route.url)
			return nil
		}
		
		let host = url.host() ?? ""
		let path = "\(host)\(url.path())"
		switch path {
		case "onboarding", "landing", "user/privacyPolicy", "user/termOfService", "user/thirdPartySDKInfo", "login", "register":
			// 新手引导/登录/注册直接不处理
			return route
		default: break
		}
		
	
		if Setting.hasWelcomeBefore {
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
					to: Route.onboarding,
					ctx: completionHandler
				) != nil {
					return
				}
				cont.resume(returning: ())
			}
		}
	}
	
}
