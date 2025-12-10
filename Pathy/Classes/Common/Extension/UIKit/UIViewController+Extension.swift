//
//  UIViewController+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit

protocol UIViewControllerReturnProtocol {
    var isShieldGestureBack: Bool { get set }
}

extension UIViewController: UIViewControllerReturnProtocol {
    static var budShieldGesturKey: UInt8 = 0

    /// Whether to mask the return gesture
    var isShieldGestureBack: Bool {
        get {
            return objc_getAssociatedObject(self, &UIViewController.budShieldGesturKey) as? Bool ?? false
        }
        set {
            objc_setAssociatedObject(self, &UIViewController.budShieldGesturKey, newValue, .OBJC_ASSOCIATION_ASSIGN)
        }
    }
}
