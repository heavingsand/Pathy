//
//  BUDAlertButtonAction.swift
//  ZYLight
//
//  Created by Pan on 2022/10/12.
//

import Foundation
import UIKit

/// action风格
public enum BUDAlertActionStyle {
    // 标题
    case title(_ string: String, color: UIColor = UIColor(hexString: "#FFFFFF", alpha: 0.58), font: UIFont = UIFont.systemFont(ofSize: 16, weight: .regular))
    // 确认
    case confirm
    // 取消
    case cancel
}

public struct BUDAlertButtonAction: BUDAlertActionProtocol, Equatable {
    
    // MARK: - Property
    
    /// action配置
    public var config: BUDAlertActionConfiguration = BUDAlertActionConfiguration()
    
    /// 类型
    public var style: BUDAlertActionStyle
    
    /// action按钮
    public var actionButton: UIButton
    
    // MARK: - 初始化方法
    
    init(style: BUDAlertActionStyle) {
        self.style = style

        actionButton = UIButton(type: .custom)
        switch style {
        case .title(let title, let color, let font):
            titleText = title
            titleColor = color
            titleFont = font
        case .confirm:
            titleText = "确定"
            titleFont = UIFont.systemFont(ofSize: 16, weight: .medium)
            titleColor = UIColor(hexString: "#59A1FF", alpha: 1.0)
        case .cancel:
            titleText = "取消"
            titleFont = UIFont.systemFont(ofSize: 16, weight: .medium)
            titleColor = UIColor(hexString: "#FFFFFF", alpha: 0.58)
        }
        actionButton.titleLabel?.adjustsFontSizeToFitWidth = true
        let highlightedColor = UIColor(hexString: actionColor.hexString(), alpha: 0.23)
        actionButton.setBackgroundImage(UIImage.imageWithColor(color: highlightedColor), for: .highlighted)
        actionButton.setBackgroundImage(UIImage.imageWithColor(color: actionColor), for: .normal)
        actionButton.setBackgroundImage(UIImage.imageWithColor(color: actionColor), for: .disabled)
    }
    
    public static func == (lhs: BUDAlertButtonAction, rhs: BUDAlertButtonAction) -> Bool {
        return lhs.actionButton.isEqual(rhs.actionButton)
    }
    
    public var titleText: String {
        get {
            return config.titleText
        }
        set {
            config.titleText = newValue
            actionButton.setTitle(newValue, for: .normal)
        }
    }
    
    public var titleFont: UIFont {
        get {
            return config.titleFont
        }
        set {
            config.titleFont = newValue
            actionButton.titleLabel?.font = newValue
        }
    }
    
    public var titleColor: UIColor {
        get {
            return config.titleColor
        }
        set {
            config.titleColor = newValue
            actionButton.setTitleColor(newValue, for: .normal)
            actionButton.setTitleColor(UIColor(hexString: newValue.hexString(), alpha: 0.3), for: .disabled)
        }
    }
    
    public var isDisabled: Bool {
        get {
            return config.isDisabled
        }
        set {
            config.isDisabled = newValue
            actionButton.isEnabled = !newValue
        }
    }
    
}
