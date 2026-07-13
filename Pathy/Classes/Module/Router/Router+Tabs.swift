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
		register(path: "main") { route, _ in
			let vc = MainViewController()
			vc.BUD.setTransitionStyle(.root)
			return vc
		}

		register(path: "home") { route, _ in
			// 兜底路由：以 `.root` 替换为 MainVC，并选中 home tab（默认 index 0）
			let vc = MainViewController()
			vc.BUD.setTransitionStyle(.root)
			return vc
		}
	}
}
