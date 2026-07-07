//
//  BUDSettingDefine.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/16.
//

import Foundation

public struct Setting {
    
    /// 包类型
    enum PackageType {
        /// 正常
        case normal
        /// 推广
        case promotion
        
        /// header描述
        var headerDescription: String {
            switch self {
            case .normal:
                return "0"
            case .promotion:
                return "kol"
            }
        }
    }
    
    /// App 包类型
    static let appPackageType: PackageType = .normal

    /// 是否第一次启动
    static var hasLaunchedBefore: Bool {
        get {
            return UserDefaults.standard.object(forKey: "BUDSetting.hasLaunchedBefore") as? Bool ?? false
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "BUDSetting.hasLaunchedBefore")
        }
    }
    
    /// 是否展示过欢迎页
//    static var hasWelcomeBefore: Bool {
//        get {
//            return UserDefaults.standard.object(forKey: "BUDSetting.hasWelcomeBefore") as? Bool ?? false
//        }
//        set {
//            UserDefaults.standard.set(newValue, forKey: "BUDSetting.hasWelcomeBefore")
//        }
//    }
  
    /// 是否曾经成功订阅过会员
//    static var hasEverSubscribed: Bool {
//        get {
//            return UserDefaults.standard.object(forKey: "BUDSetting.hasEverSubscribed") as? Bool ?? false
//        }
//        set {
//            UserDefaults.standard.set(newValue, forKey: "BUDSetting.hasEverSubscribed")
//        }
//    }
}
