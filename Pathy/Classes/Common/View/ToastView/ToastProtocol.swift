//
//  BUDToastProtocol.swift
//  ZYLight
//
//  Created by Pan on 2022/11/15.
//

import UIKit

public class ToastConfiguration {
    
    /// Toast显示位置
    public enum Position {
        case top
        case center
        case bottom
    }
    
    /// 背景颜色
    public var backColor: UIColor = UIColor(hexString: "#000000", alpha: 0.4)
    
    /// 是否禁用手势
    public var isDisableGesture: Bool = false
    
    /// 圆角
    public var radius: Double = 16
    
    /// 标题
    public var titleText: String = ""

    /// 标题字体
    public var titleFont: UIFont = .bud.regularAvenir(size: 14)

    /// 标题字体颜色
    public var titleColor: UIColor = UIColor(hexString: "#FFFFFF")
    
    /// 标题对齐方式
    public var titleAlignment: NSTextAlignment = .center

    /// 内容
    public var contentText: String = ""

    /// 内容字体
    public var contentFont: UIFont = UIFont.systemFont(ofSize: 12, weight: .regular)

    /// 内容字体颜色
    public var contentColor: UIColor = UIColor(hexString: "#FFFFFF", alpha: 0.58)
    
    /// 内容对齐方式
    public var contentAlignment: NSTextAlignment = .natural
    
    /// 最大宽度
    public var maxWidth: Double = UIScreen.main.bounds.size.width
    
    /// 计算宽度
    public var calculateWidth: Double?
    
    /// 计算高度
    public var calculateHeight: Double?
    
    /// 上边距
    public var topMargin: Double = 0
    
    /// 下边距
    public var bottomMargin: Double = 0
    
    /// 左边距
    public var leftMargin: Double = 14
    
    /// 右边距
    public var rightMargin: Double = 14
    
    /// 位置
    public var position: Position = .center
}

public protocol ToastProtocol where Self: UIView {
    
    /// 弹框配置信息
    var configuration: ToastConfiguration { get set }
    
    /// 背景颜色
    var backColor: UIColor { get set }
    
    /// 视图圆角
    var radius: Double { get set }
    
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
    
    /// 最大宽度
    var maxWidth: Double { get set }
    
    /// 计算宽度
    var calculateWidth: Double? { get set }
    
    /// 计算高度
    var calculateHeight: Double? { get set }
    
    /// 上边距
    var topMargin: Double { get set }
    
    /// 下边距
    var bottomMargin: Double { get set }
    
    /// 左边距
    var leftMargin: Double { get set }
    
    /// 右边距
    var rightMargin: Double { get set }
    
    /// 位置
    var position: ToastConfiguration.Position { get set }
}

extension ToastProtocol {
    
    /// 背景颜色
    public var backColor: UIColor {
        get {
            return configuration.backColor
        }
        set {
            configuration.backColor = newValue
        }
    }
    
    /// 视图圆角
    public var radius: Double {
        get {
            return configuration.radius
        }
        set {
            configuration.radius = newValue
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
    
    /// 最大宽度
    public var maxWidth: Double {
        get {
            return configuration.maxWidth
        }
        set {
            configuration.maxWidth = newValue
        }
    }
    
    /// 计算宽度
    public var calculateWidth: Double? {
        get {
            return configuration.calculateWidth
        }
        set {
            configuration.calculateWidth = newValue
        }
    }
    
    /// 计算高度
    public var calculateHeight: Double? {
        get {
            return configuration.calculateHeight
        }
        set {
            configuration.calculateHeight = newValue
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
    
    /// 位置
    public var position: ToastConfiguration.Position {
        get {
            return configuration.position
        }
        set {
            configuration.position = newValue
        }
    }
}
