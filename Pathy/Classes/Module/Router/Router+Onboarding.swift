//
//  Router+Onboarding.swift
//  Voca
//
//  Created by liujie on 2026/3/27.
//

import UIKit

/// Landing 专用导航容器。
/// Why: `BUDNavigator` 在 `.root` 切换前会按类名匹配根 TabBar 的子控制器，命中即切到对应 tab。
/// MainViewController 的内容 tab 都是 `BUDNavigationController`（中间「+」为普通占位控制器，不参与匹配），
/// 若 landing 也直接用 `BUDNavigationController` 包装，会被首个 tab（home）吃掉 `.root` 跳转。
private final class _LandingNavigationController: NavigationController {}

extension Router {
	func registerOnboardingRoutes() {
		register(path: "landing") {
			route,
			ctx in
			let landingVC = LandingViewController()
			landingVC.onContinue = ctx as? (() -> Void)
			let vc = _LandingNavigationController(
				rootViewController: landingVC
			)

			vc.BUD.setTransitionStyle(.root)
			return vc
		}
		register(path: "onboarding") {
			route,
			ctx in
			let vc = OnboardingViewController()
			vc.onContinue = ctx as? (() -> Void)
			vc.BUD.setTransitionStyle(.root)
			return vc
		}
		register(path: "onboarding/tryForFree") {
			route,
			ctx in
			let vc = TryForFreeViewController()
			vc.onContinue = ctx as? (() -> Void)
			vc.BUD.setTransitionStyle(.root)
			return vc
		}
		register(path: "onboarding/trialReminder") {
			route,
			ctx in
			let vc = TrialReminderViewController()
			vc.onContinue = ctx as? (() -> Void)
			vc.BUD.setTransitionStyle(.root)
			return vc
		}
	}
}
