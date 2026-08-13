//
//  SceneDelegate.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import UIKit
import Defaults

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

	private var router: Router!
	/// 冷启动过渡启动屏：window 创建后 rootViewController 仍为 nil，
	/// 初始路由解析（含 refreshSubscriptionStatus）期间用它覆盖窗口，避免黑屏。
	private var splashView: UIView?
	/// 开屏是否已彻底移除：ATT 弹框绝不能压在开屏上
	private var isSplashDismissed = false
	/// ATT 每次启动只请求一次
	private var hasRequestedATT = false

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }
			// 冷启动即创建订阅管理器，启动交易监听（处理续期/退款/Ask-to-Buy 批准等离线交易）
			_ = SubscriptionManager.shared
			router = Router()
			window = router.start(in: windowScene) { [weak self, weak router] vc in
				Task { @MainActor [weak self, weak router] in
					for urlContext in connectionOptions.urlContexts {

						await router?.open(url: urlContext.url)
					}
					for activity in connectionOptions.userActivities {
						if let url = Self.deepLinkURL(from: activity) {
							await router?.open(url: url)
						}
					}
					// 初始路由已解析、根控制器就绪，淡出过渡启动屏
					self?.dismissSplash()
				}
			}
			window?.router = router
			// 首帧即叠上启动屏，遮住 rootViewController 尚未安装的空白窗口
			showSplash()
			if #available(iOS 17.0, *) {
				windowScene.traitOverrides.userInterfaceStyle = .light
			} else {
				window?.overrideUserInterfaceStyle = .light
			}
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Called as the scene is being released by the system.
        // This occurs shortly after the scene enters the background, or when its session is discarded.
        // Release any resources associated with this scene that can be re-created the next time the scene connects.
        // The scene may re-connect later, as its session was not necessarily discarded (see `application:didDiscardSceneSessions` instead).
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // 兜住「开屏动画结束时场景尚未 active」的顺序，一次性标记保证不重复弹框
        requestATTIfNeeded(in: scene)
        // AppsFlyer 官方推荐每次 active 时 start（session 计数）
        AnalyticService.shared.start()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Called when the scene will move from an active state to an inactive state.
        // This may occur due to temporary interruptions (ex. an incoming phone call).
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // Called as the scene transitions from the background to the foreground.
        // Use this method to undo the changes made on entering the background.
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // Called as the scene transitions from the foreground to the background.
        // Use this method to save data, release shared resources, and store enough scene-specific state information
        // to restore the scene back to its current state.
    }
	

	func scene(
		_ scene: UIScene,
		openURLContexts URLContexts: Set<UIOpenURLContext>
	) {
		guard let scene = scene as? UIWindowScene else { return }
		Task {
			for URLContext in URLContexts {
				await scene.keyWindow?.router?.open(url: URLContext.url)
			}
		}
	}
    // MARK: - Private Method

		/// 在 window 上叠加 `LaunchScreen.storyboard` 视图，画面与系统启动屏一致，衔接无缝。
		private func showSplash() {
			guard let window,
						let splash = UIStoryboard(name: "LaunchScreen", bundle: nil)
							.instantiateInitialViewController()?.view else {
				return
			}
			splash.frame = window.bounds
			splash.autoresizingMask = [.flexibleWidth, .flexibleHeight]
			window.addSubview(splash)
			splashView = splash
		}

		/// 淡出并移除过渡启动屏。移除完成后才允许弹 ATT，
		/// 注意淡出是 0.25s 异步动画，本方法返回时开屏仍在屏幕上。
		private func dismissSplash() {
			guard let splash = splashView else {
				// showSplash 未成功（storyboard 缺失）时也要放行，否则 ATT 永远不触发
				markSplashDismissed()
				return
			}
			splashView = nil
			UIView.animate(withDuration: 0.25) {
				splash.alpha = 0
			} completion: { [weak self] _ in
				splash.removeFromSuperview()
				self?.markSplashDismissed()
			}
		}

		private func markSplashDismissed() {
			isSplashDismissed = true
			guard let scene = window?.windowScene else { return }
			requestATTIfNeeded(in: scene)
		}

		/// 开屏已移除 + 场景已激活时请求一次 ATT 授权。
		/// 场景未 active 时调用 ATTrackingManager 不弹窗、直接返回 denied，故两个条件必须都满足
		private func requestATTIfNeeded(in scene: UIScene) {
			guard isSplashDismissed, !hasRequestedATT,
						scene.activationState == .foregroundActive else {
				return
			}
			hasRequestedATT = true
			Task { await AnalyticService.shared.requestForATTAuthorization() }
		}

		/// 将 Universal Link `https://***.com/link/<host>/<path>?<query>`
		/// 转成内部 scheme `pathy://<host>/<path>?<query>` 给 BUDRouter 处理。
		private static func deepLinkURL(from activity: NSUserActivity) -> URL? {
			guard activity.activityType == NSUserActivityTypeBrowsingWeb,
						let webURL = activity.webpageURL,
						var components = URLComponents(url: webURL, resolvingAgainstBaseURL: false) else {
				return nil
			}
			let prefix = "/link/"
			guard components.path.hasPrefix(prefix) else { return nil }
			let trimmed = String(components.path.dropFirst(prefix.count))
			let segments = trimmed.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
			guard let first = segments.first, !first.isEmpty else { return nil }
			components.scheme = Router.appScheme
			components.host = String(first)
			components.path = segments.count > 1 ? "/" + segments[1] : ""
			return components.url
		}
}

private enum AssociatedKeys {
	static var router = UInt8()
}

fileprivate extension UIWindow {
	var router: Router? {
		get { getAssociatedValue(for: &AssociatedKeys.router) }
		set {
			setAssociatedValue(
				newValue,
				for: &AssociatedKeys.router,
				policy: .OBJC_ASSOCIATION_RETAIN_NONATOMIC
			)
		}
	}
}

extension BUDWrapper where Base: UIWindow {
	
	var router: Router? {
		get { base.router }
	}
}
