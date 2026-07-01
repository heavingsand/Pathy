//
//  Router+Tabs.swift
//  Voca
//
//  Created by liujie on 2026/3/27.
//

import UIKit
import BUDRouterKit

extension Router {
	func registerTabsRoutes() {
//		register(path: "main") { route, _ in
//			let vc = MainViewController()
//			vc.BUD.setTransitionStyle(.root)
//			return vc
//		}

		
		register(path: "home") { route, _ in
			// 已存在 MainVC 时由 `RouteInterceptor` 拦截切到 home tab（不命中此 factory）；
			// 此处兜底"MainVC 不存在"的场景（如 Landing 进入登录页后注册/登录成功），
			// 直接以 `.root` 替换为 MainVC，并选中 home tab。
			let vc = BaseNavigationController(rootViewController: HomeViewController())
			vc.BUD.setTransitionStyle(.root)
			return vc
		}
	}
}
