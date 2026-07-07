//
//  Router+Settings.swift
//  Pathy
//
//  Created by liujie on 2026/7/1.
//



import UIKit
import BUDRouterKit
import BUDWebKit
import MessageUI

extension Router {
	func registerSettingsRoutes() {
		register(path: "settings") { _, _ in
			let vc = NavigationController(rootViewController: SettingsViewController())
			vc.BUD.setTransitionStyle(.present(.fullScreen))
			return vc
		}
		register(path: "settings/supportEmail") { context in
			guard MFMailComposeViewController.canSendMail() else {
				throw RouteError.init(message: "Unable to send email.")
			}
		} builder: { _, _ in
			let mailComposeVC = MFMailComposeViewController()
			mailComposeVC.mailComposeDelegate = self
			mailComposeVC.setToRecipients(["support@budcreate.xyz"])
			mailComposeVC.BUD.setTransitionStyle(.present(.formSheet))
			return mailComposeVC
		}
		
		register(path: "settings/privacyPolicy") { context in
			return context.fromViewController?.navigationController != nil
		} builder: {
			hasNav,
			_ in
		
			let webVC =  WebViewController(
				title: "Privacy Policy",
				 url: "https://ai-picslide-h5.budcreate.xyz/privacy-policy.html"
			 )
			
			let vc = hasNav ? webVC : NavigationController(
				rootViewController: webVC
			)
			
			vc.BUD.setTransitionStyle(hasNav ? .push : .present(.fullScreen))
			return vc
		}

		register(path: "settings/termOfService") { context in
			return context.fromViewController?.navigationController != nil
		} builder: {
			hasNav,
			_ in
			let webVC = WebViewController(
				title: "Terms of Service",
				url: "https://ai-picslide-h5.budcreate.xyz/terms-of-service.html"
			)
			
			
			let vc = hasNav ? webVC : NavigationController(
				rootViewController: webVC
			)
			
			vc.BUD.setTransitionStyle(hasNav ? .push : .present(.fullScreen))
			return vc
		}

	}
}
