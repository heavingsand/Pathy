//
//  BUDAlertProtocol.swift
//  ZYLight
//
//  Created by Pan on 2022/10/12.
//

import UIKit

/// 弹框配置
public class BUDAlertConfiguration {
    
    /// 整体背景视图
    public var backColor: UIColor = UIColor(hexString: "#222324", alpha: 1.0)
    
    /// 视图宽度
    public var alertWidth: Double = 300

    /// 视图圆角
    public var alertCornerRadius: Double = 16
    
    /// 圆角类型
    public var alertCorners: UIRectCorner = [.allCorners]

    /// 标题
    public var titleText: String = ""

    /// 标题字体
    public var titleFont: UIFont = UIFont.systemFont(ofSize: 16, weight: .medium)

    /// 标题字体颜色
    public var titleColor: UIColor = UIColor(hexString: "#FFFFFF", alpha: 0.9)
    
    /// 标题对齐方式
    public var titleAlignment: NSTextAlignment = .center
    
    /// 标题行高
    public var titleLineHeight: CGFloat?

    /// 内容
    public var contentText: String = ""

    /// 内容字体
    public var contentFont: UIFont = UIFont.systemFont(ofSize: 14, weight: .regular)

    /// 内容字体颜色
    public var contentColor: UIColor = UIColor(hexString: "#FFFFFF", alpha: 0.58)
    
    /// 内容对齐方式
    public var contentAlignment: NSTextAlignment = .natural
    
    /// 内容行高
    public var contentLineHeight: CGFloat?
    
    /// 上边距
    public var topMargin: Double = 0
    
    /// 下边距
    public var bottomMargin: Double = 0
    
    /// 左边距
    public var leftMargin: Double = 20
    
    /// 右边距
    public var rightMargin: Double = 20
}

public protocol BUDAlertProtocol where Self: UIView {
    
    /// 弹框配置信息
    var configuration: BUDAlertConfiguration { get set }
    
    /// 整体背景颜色
    var backColor: UIColor { get set }
    
    /// alert视图宽度
    var alertWidth: Double { get set }
    
    /// 视图圆角
    var alertCornerRadius: Double { get set }
    
    /// 圆角类型
    var alertCorners: UIRectCorner { get set }

    /// 标题
    var titleText: String { get set }

    /// 标题字体
    var titleFont: UIFont { get set }

    /// 标题字体颜色
    var titleColor: UIColor { get set }
    
    /// 标题对齐方式
    var titleAlignment: NSTextAlignment { get set }

    /// 内容
    var contentText: String { get set }

    /// 内容字体
    var contentFont: UIFont { get set }

    /// 内容字体颜色
    var contentColor: UIColor { get set }
    
    /// 标题对齐方式
    var contentAlignment: NSTextAlignment { get set }
    
    /// 上边距
    var topMargin: Double { get set }
    
    /// 下边距
    var bottomMargin: Double { get set }
    
    /// 左边距
    var leftMargin: Double { get set }
    
    /// 右边距
    var rightMargin: Double { get set }
    
    /// 添加按钮事件
    func add(action: BUDAlertButtonAction)
}

extension BUDAlertProtocol {
    
    /// 整体背景颜色
    public var backColor: UIColor {
        get {
            return configuration.backColor
        }
        set {
            configuration.backColor = newValue
        }
    }
    
    /// alert视图宽度
    public var alertWidth: Double {
        get {
            return configuration.alertWidth
        }
        set {
            configuration.alertWidth = newValue
        }
    }
    
    /// 视图圆角
    public var alertCornerRadius: Double {
        get {
            return configuration.alertCornerRadius
        }
        set {
            configuration.alertCornerRadius = newValue
        }
    }
    
    /// 视图圆角
    public var alertCorners: UIRectCorner {
        get {
            return configuration.alertCorners
        }
        set {
            configuration.alertCorners = newValue
        }
    }
    
    /// 标题
    public var titleText: String {
        get {
            return configuration.titleText
        }
        set {
            configuration.titleText = newValue
        }
    }
    
    /// 标题字体
    public var titleFont: UIFont {
        get {
            return configuration.titleFont
        }
        set {
            configuration.titleFont = newValue
        }
    }
    
    /// 标题字体颜色
    public var titleColor: UIColor {
        get {
            return configuration.titleColor
        }
        set {
            configuration.titleColor = newValue
        }
    }
    
    /// 标题对齐方式
    public var titleAlignment: NSTextAlignment {
        get {
            return configuration.titleAlignment
        }
        set {
            configuration.titleAlignment = newValue
        }
    }
    
    /// 标题行高
    public var titleLineHeight: CGFloat? {
        get {
            return configuration.titleLineHeight
        }
        set {
            configuration.titleLineHeight = newValue
        }
    }
    
    /// 内容
    public var contentText: String {
        get {
            return configuration.contentText
        }
        set {
            configuration.contentText = newValue
        }
    }
    
    /// 内容字体
    public var contentFont: UIFont {
        get {
            return configuration.contentFont
        }
        set {
            configuration.contentFont = newValue
        }
    }
    
    /// 内容字体颜色
    public var contentColor: UIColor {
        get {
            return configuration.contentColor
        }
        set {
            configuration.contentColor = newValue
        }
    }
    
    /// 内容对齐方式
    public var contentAlignment: NSTextAlignment {
        get {
            return configuration.contentAlignment
        }
        set {
            configuration.contentAlignment = newValue
        }
    }
    
    /// 内容行高
    public var contentLineHeight: CGFloat? {
        get {
            return configuration.contentLineHeight
        }
        set {
            configuration.contentLineHeight = newValue
        }
    }
    
    /// 上边距
    public var topMargin: Double {
        get {
            return configuration.topMargin
        }
        set {
            configuration.topMargin = newValue
        }
    }
    
    /// 下边距
    public var bottomMargin: Double {
        get {
            return configuration.bottomMargin
        }
        set {
            configuration.bottomMargin = newValue
        }
    }
    
    /// 左边距
    public var leftMargin: Double {
        get {
            return configuration.leftMargin
        }
        set {
            configuration.leftMargin = newValue
        }
    }
    
    /// 右边距
    public var rightMargin: Double {
        get {
            return configuration.rightMargin
        }
        set {
            configuration.rightMargin = newValue
        }
    }
    
    /// 添加按钮事件
    public func add(action: BUDAlertButtonAction) {}
    
}

