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
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }
			// 冷启动即创建订阅管理器，启动交易监听（处理续期/退款/Ask-to-Buy 批准等离线交易）
			_ = SubscriptionManager.shared
			router = Router()
			window = router.start(in: windowScene) { [weak router] vc in
				Task { [weak router] in
					for urlContext in connectionOptions.urlContexts {
						
						await router?.open(url: urlContext.url)
					}
					for activity in connectionOptions.userActivities {
						if let url = Self.deepLinkURL(from: activity) {
							await router?.open(url: url)
						}
					}
				}
			}
			window?.router = router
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
        // Called when the scene has moved from an inactive state to an active state.
        // Use this method to restart any tasks that were paused (or not yet started) when the scene was inactive.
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
