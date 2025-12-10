//
//  BUDScreenDefine.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/7.
//

import Foundation
import UIKit

/// 获得app根视图场景
public let kRootWindowScene = UIApplication.shared.connectedScenes
    .compactMap({ $0 as? UIWindowScene })
    .first

/// 获取key windows
/// 获取当前活跃scene的key window，支持多个scene的场景
public let keyWindow = kRootWindowScene?.windows.first(where: { $0.isKeyWindow })

/// 安全区域的内边距
public let kSafeAreaInsets = keyWindow?.safeAreaInsets ?? .zero

/// 底部安全距离
public let kBottomSafeInset = kSafeAreaInsets.bottom

/// 获取状态栏的高度
public let kStatusBarHeight = kRootWindowScene?.statusBarManager?.statusBarFrame.height ?? 0

/// 状态栏+导航栏的高度
public let kNavigationBarHeight = 44.0 + kStatusBarHeight

/// 获取屏幕的宽度
public let kScreenWidth = UIScreen.main.bounds.width

/// 获取屏幕的高度
public let kScreenHeight = UIScreen.main.bounds.height

/// tabBarHeight的高度
public let kTabBarHeight: CGFloat = 49.0
public let kTabBarFullHeight = kSafeAreaInsets.bottom + kTabBarHeight

/// 判断小屏设备
/// iPhone SE iPhone6 没有刘海的小手机
public let isSmallScreen = kScreenHeight <= 667
