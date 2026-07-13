//
//  Router+Paywall.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import BUDRouterKit
import UIKit

extension Router {
	func registerPaywallRoutes() {
		register(path: "paywall") { route, ctx in
			guard !SubscriptionManager.isExpert else {
				(ctx as? (() -> Void))?()
				return nil
			}
			class PaywallVC: NavigationController{}
			let closable = route.parameters.bud.boolValue(for: "closable") ?? true
			let paywallVC = PaywallViewController(closable: closable)
			if let onClose = ctx as? (() -> Void) {
				paywallVC.onClose = onClose
			}
			let vc = PaywallVC(rootViewController: paywallVC)
			// 默认全屏弹出；调用方可通过内置 routeTransitionStyle 参数覆盖（如引导链末端传 root）
			vc.BUD.setTransitionStyle(.present(.fullScreen))
			return vc
		}
	}
}
