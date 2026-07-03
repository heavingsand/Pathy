//
//  Router+User.swift
//  Pathy
//
//  Created by liujie on 2026/7/1.
//



import UIKit
import BUDRouterKit
import BUDWebKit

extension Router {
	func registerUserRoutes() {
//		register(path: "main") { route, _ in
//			let vc = MainViewController()
//			vc.BUD.setTransitionStyle(.root)
//			return vc
//		}

		
		register(path: "user/privacyPolicy") { context in
			return context.fromViewController?.navigationController != nil
		} builder: {
			hasNav,
			_ in
		
			let webVC =  WebViewController(
				title: "Privacy Policy",
				 url: "https://ai-picslide-h5.budcreate.xyz/privacy-policy.html"
			 )
			
			let vc = hasNav ? webVC : BaseNavigationController(
				rootViewController: webVC
			)
			
			vc.BUD.setTransitionStyle(hasNav ? .push : .present(.fullScreen))
			return vc
		}

		register(path: "user/termOfService") { context in
			return context.fromViewController?.navigationController != nil
		} builder: {
			hasNav,
			_ in
			let webVC = WebViewController(
				title: "Terms of Service",
				url: "https://ai-picslide-h5.budcreate.xyz/terms-of-service.html"
			)
			
			
			let vc = hasNav ? webVC : BaseNavigationController(
				rootViewController: webVC
			)
			
			vc.BUD.setTransitionStyle(hasNav ? .push : .present(.fullScreen))
			return vc
		}

	}
}
