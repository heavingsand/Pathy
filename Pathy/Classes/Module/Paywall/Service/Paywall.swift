//
//  Paywall.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import Defaults
import UIKit

/// 付费墙门禁：会员功能入口调用 tryPass——会员直接放行；
/// 非会员拉起付费墙并等待其关闭，订阅成功放行、直接关闭则拦截
enum Paywall {

	/// - Returns: 是否放行（已是会员，或在付费墙中完成订阅/恢复）
	@MainActor
	static func tryPass(from viewController: UIViewController) async -> Bool {
		if SubscriptionManager.shared.isSubscribed { return true }
		guard let router = viewController.view.window?.bud.router else { return false }
		// 订阅过的可关闭，从未订阅过的须订阅成功才放行（全局 closable 规则）
		let closable = Defaults[.hasSubscribed]
		// 不传 ctx：付费墙自行 dismiss（关闭/购买成功），路由 onDismiss 回调后按订阅态判定
		await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
			Task { @MainActor in
				let paywallVC = await router.open(
					route: .paywall(closable: closable),
					onDismiss: {
						cont.resume(returning: ())
					}
				)
				if paywallVC == nil {
					cont.resume(returning: ())
				}
			}
		}
		// 购买成功到 isSubscribed 更新要走异步权益流，dismiss 回调时可能尚未落值；
		// 主动刷新本地 entitlement 后再判定，消除竞态
		return await SubscriptionManager.shared.refreshSubscriptionStatus()
	}
}
