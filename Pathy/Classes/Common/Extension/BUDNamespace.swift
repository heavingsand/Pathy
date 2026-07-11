//
//  BUDNamespace.swift
//  Pathy
//
//  Created by liujie on 2026/7/1.
//

import UIKit
import SwiftUI

/// `.bud` 命名空间包装器
///
/// 仿 Kingfisher `.kf` 范式，把项目自定义拓展统一收敛到 `.bud` 命名空间下，
/// 避免直接污染 UIKit / SwiftUI 类型自身的 API 表面。
public struct BUDWrapper<Base> {
    public let base: Base
    public init(_ base: Base) { self.base = base }
}

/// 具备 `.bud` 命名空间能力的类型
public protocol BUDCompatible {}

extension BUDCompatible {

    /// 实例命名空间入口：`someView.bud.xxx()`
    public var bud: BUDWrapper<Self> {
        get { BUDWrapper(self) }
        set {}
    }

    /// 静态命名空间入口：`UIFont.bud.xxx()`
    public static var bud: BUDWrapper<Self>.Type {
        get { BUDWrapper<Self>.self }
        set {}
    }
}

// MARK: - Conformances

// UILabel / UIButton / UIControl 等作为 UIView 子类自动继承 `.bud`
extension UIView: BUDCompatible {}
extension UIFont: BUDCompatible {}
extension UIColor: BUDCompatible {}
extension Font: BUDCompatible {}
