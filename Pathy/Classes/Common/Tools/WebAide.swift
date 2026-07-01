//
//  BUDWebAide.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import Foundation
import UIKit

class WebAide {
    
    /// 展示隐私政策页面
    static func showPrivacyPolicy() {
        let path = "https://ai-picslide-h5.budcreate.xyz/privacy-policy.html"
        let title = "Privacy Policy"
        showWeb(title: title, url: path)
    }
    
    /// 展示用户协议页面
    static func showTermOfService() {
        let path = "https://ai-picslide-h5.budcreate.xyz/terms-of-service.html"
        let title = "Terms of Service"
        showWeb(title: title, url: path)
    }
    
    /// 展示 webview
    static func showWeb(title: String, url: String) {
			let vc = BaseNavigationController(rootViewController: BaseWebViewController(title: title, url: url))
        vc.modalPresentationStyle = .overFullScreen
        Helper.currentTopViewController()?.present(vc, animated: true, completion: nil)
    }
    
}
