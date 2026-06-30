//
//  NSObject+ViewController.swift
//  BudGlobal
//
//  Created by Rock on 2021/9/29.
//

import Foundation
import UIKit

public class Helper {
    
    /// 获取当前页面
    public static func currentTopViewController() -> UIViewController? {
				let keyWindow = UIApplication.shared.connectedScenes
				.compactMap({ $0 as? UIWindowScene }).first?.keyWindow
        if let rootViewController = keyWindow?.rootViewController {
            return currentTopViewController(rootViewController: rootViewController)
        } else {
            return nil
        }
    }
    
    public static func currentTopViewController(rootViewController: UIViewController) -> UIViewController {
        if (rootViewController.isKind(of: UITabBarController.self)) {
            let tabBarController = rootViewController as! UITabBarController
            return currentTopViewController(rootViewController: tabBarController.selectedViewController!)
        }
        if (rootViewController.isKind(of: UINavigationController.self)) {
            let navigationController = rootViewController as! UINavigationController
            return currentTopViewController(rootViewController: navigationController.visibleViewController!)
        }
        if ((rootViewController.presentedViewController) != nil) {
            return currentTopViewController(rootViewController: rootViewController.presentedViewController!)
        }
        return rootViewController
    }
    
}
