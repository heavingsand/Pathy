//
//  BUDAlertActionProtocol.swift
//  ZYLight
//
//  Created by Pan on 2023/2/14.
//

import UIKit

/// action按钮事件回调
public typealias BUDAlertActionHandler = ((_ action: BUDAlertActionProtocol?) -> Void)

/// action配置
public class BUDAlertActionConfiguration {
    
    /// 图标名
    public var icon: UIImage?
    
    /// 标题
    public var titleText: String = ""

    /// 标题字体
    public var titleFont: UIFont = UIFont.systemFont(ofSize: 16, weight: .regular)

    /// 标题字体颜色
    public var titleColor: UIColor = UIColor(hexString: "#FFFFFF", alpha: 0.58)
    
    /// 按钮高度
    public var actionHeight: Double = 44
    
    /// 按钮颜色
    public var actionColor: UIColor = UIColor(hexString: "#222324", alpha: 1.0)
    
    /// 禁用态
    public var isDisabled: Bool = false
    
    /// 点击是否关闭视图
    public var isClickClose: Bool = true
    
    /// 关闭回调
    public var closeHandler: BUDAlertActionHandler?
    
    /// 按钮回调
    public var handler: BUDAlertActionHandler?
    
}

public protocol BUDAlertActionProtocol {
    
    /// action配置信息
    var config: BUDAlertActionConfiguration { get set }
    
    /// 图标
    var icon: UIImage? { get set }
    
    /// 标题
    var titleText: String { get set }

    /// 标题字体
    var titleFont: UIFont { get set }

    /// 标题字体颜色
    var titleColor: UIColor { get set }
    
    /// 按钮高度
    var actionHeight: Double { get set }
    
    /// 按钮颜色
    var actionColor: UIColor { get set }
    
    /// 禁用态
    var isDisabled: Bool { get set }
    
    /// 点击是否关闭视图
    var isClickClose: Bool { get set }
    
    /// 关闭回调
    var closeHandler: BUDAlertActionHandler? { get set }
    
    /// 按钮回调
    var handler: BUDAlertActionHandler? { get set }
}

extension BUDAlertActionProtocol {
    
    /// 图标
    public var icon: UIImage? {
        get {
            return config.icon
        }
        set {
            config.icon = newValue
        }
    }
    
    /// 标题
    public var titleText: String {
        get {
            return config.titleText
        }
        set {
            config.titleText = newValue
        }
    }
    
    /// 标题字体
    public var titleFont: UIFont {
        get {
            return config.titleFont
        }
        set {
            config.titleFont = newValue
        }
    }
    
    /// 标题字体颜色
    public var titleColor: UIColor {
        get {
            return config.titleColor
        }
        set {
            config.titleColor = newValue
        }
    }
    
    /// 按钮高度
    public var actionHeight: Double {
        get {
            return config.actionHeight
        }
        set {
            config.actionHeight = newValue
        }
    }
    
    /// 按钮颜色
    public var actionColor: UIColor {
        get {
            return config.actionColor
        }
        set {
            config.actionColor = newValue
        }
    }
    
    /// 禁用态
    public var isDisabled: Bool {
        get {
            return config.isDisabled
        }
        set {
            config.isDisabled = newValue
        }
    }
    
    /// 点击是否关闭视图
    public var isClickClose: Bool {
        get {
            return config.isClickClose
        }
        set {
            config.isClickClose = newValue
        }
    }
    
    /// 关闭回调
    public var closeHandler: BUDAlertActionHandler? {
        get {
            return config.closeHandler
        }
        set {
            config.closeHandler = newValue
        }
    }
    
    /// 按钮回调
    public var handler: BUDAlertActionHandler? {
        get {
            return config.handler
        }
        set {
            config.handler = newValue
        }
    }
    
}
