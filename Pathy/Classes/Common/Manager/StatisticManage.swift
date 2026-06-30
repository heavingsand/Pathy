//
//  BUDStatisticManage.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/18.
//

import Foundation
import AppsFlyerLib
import PurchaseConnector
import UIKit
import AppTrackingTransparency
import AdSupport
import StoreKit
import ThinkingSDK

class StatisticManage: NSObject {
    
    /// 统计平台
    struct Platform: OptionSet {
        let rawValue: Int
        static let appsFlyer = Platform(rawValue: 1 << 0)
        static let thinking = Platform(rawValue: 1 << 1)
        static let all: Platform = [.appsFlyer, thinking]
    }
		/// 当前环境
			static var environment: BUDNetworkEnvironment = {
					#if DEBUG
					return .development
					#else
					return .staging
					#endif
			}()
    enum Event {
        /// 订阅页曝光
        case subscribeShow
        /// 订阅页关闭
        case subscribeClose
        /// 订阅结果
        case subscribeResult
        /// 欢迎页曝光
        case welcomePageShow
        /// homePage曝光
        case homePageShow
        /// 折扣页曝光
        case discountPageShow
        
        func rawStringFor(_ platform: Platform) -> String {
            guard platform != .all else {
                BUDLog("❌Client Code Error, please do not set platform as `all`.")
                return "error, please check client code."
            }
            if platform == .thinking {
                switch self {
                case .subscribeShow:
                    return "subscribe_page_view"
                case .subscribeClose:
                    return "close_subscribe_page"
                case .subscribeResult:
                    return "subscribe_result"
                case .welcomePageShow:
                    return "landing_page_view"
                case .homePageShow:
                    return "enter_lobby"
                case .discountPageShow:
                    return "offer_page_view"
                }
            } else if platform == .appsFlyer {
                switch self {
                case .subscribeShow:
                    return "af_subscribe_page_view"
                case .subscribeClose:
                    return "close_subscribe_page"
                case .subscribeResult:
                    return "af_subscribe_result"
                case .welcomePageShow:
                    return "af_landing_page_view"
                case .homePageShow:
                    return "af_enter_lobby"
                case .discountPageShow:
                    return "offer_page_view"
                }
            } else {
                return "unknown platform, please check client code."
            }
        }
    }
    
    // MARK: - Properties
    
    /// 单例
    static let shared = StatisticManage()
    
    // MARK: - Life Cycle
    
    override init() { }
    
    // 开启统计
    func start() {
        initializationAppsFlyer()
        initializationThinking()
        // For Scene Delegate
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(didBecomeActiveNotification),
                                               name: UIApplication.didBecomeActiveNotification,
                                               object: nil)
    }
    func initializationAppsFlyer() {
        // set the App ID & the DevKey
        AppsFlyerLib.shared().appleAppID = "id6751838634"
        AppsFlyerLib.shared().appsFlyerDevKey = "xtM8JoUoGupCrEhqjL3ntf"
#if DEBUG
//        AppsFlyerLib.shared().isDebug = true
#endif
        // Only for ATT
        AppsFlyerLib.shared().waitForATTUserAuthorization(timeoutInterval: 60)
        
        //Purchase connector implementation
        PurchaseConnector.shared().purchaseRevenueDelegate = self
        PurchaseConnector.shared().purchaseRevenueDataSource = self
        PurchaseConnector.shared().autoLogPurchaseRevenue = [.autoRenewableSubscriptions, .inAppPurchases]
        PurchaseConnector.shared().setStoreKitVersion(.SK2)
#if DEBUG
        PurchaseConnector.shared().isSandbox = true
#endif
        // For Scene Delegate
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(didBecomeActiveNotification),
                                               name: UIApplication.didBecomeActiveNotification,
                                               object: nil)
    }
    func initializationThinking() {
        let thinkingAppID = "83df419ff2a944d7a32cf9af614446d0"
        let config = TDConfig(appId: thinkingAppID, serverUrl: "https://global-receiver-ta.thinkingdata.cn")
        #if DEBUG
        // Master和Alpha环境打开debugMode, 测试同学用于测试指定设备的埋点
//        config.mode = TDMode.debug
        #endif
        TDAnalytics.start(with: config)

        let autoTrack: TDAutoTrackEventType = [
            .appStart, .appEnd, .appInstall
        ]
        TDAnalytics.enableAutoTrack(autoTrack)
        TDAnalytics.login(AppsFlyerLib.shared().getAppsFlyerUID())
        #if DEBUG
        // 打印开关
//        TDAnalytics.enableLog(true)
        #endif
        
        // 设置公共属性
        var superProperties: [String : Any] = [:]
			
        superProperties["environment"] = String(describing: Self.environment)
        superProperties["packageType"] = Setting.appPackageType.headerDescription
        TDAnalytics.setSuperProperties(superProperties)
        TDAnalytics.setDistinctId(appAccountToken().uuidString)
    }
    
    // MARK: - Method
    
    /// 日志记录
    /// - Parameters:
    ///   - platform: 统计平台
    ///   - eventName: 事件类型
    ///   - parameters: 统计参数
    func logEvent(with platform: Platform = .all, eventName: Event, parameters: [AnyHashable: Any]? = nil) {
        if platform.contains(.appsFlyer) {
            AppsFlyerLib.shared().logEvent(eventName.rawStringFor(.appsFlyer), withValues: parameters)
        }
        
        if platform.contains(.thinking) {
            TDAnalytics.track(eventName.rawStringFor(.thinking), properties: parameters)
        }
    }
    
    /// 获取appAccountToken
    /// @discussion 目前是取 deviceId 给数数平台埋点看板用
    func appAccountToken() -> UUID {
        let deviceId = TDAnalytics.getDeviceId().replacingOccurrences(of: "-", with: "")
        
        let UUIDCount: Int = 32
        var fixedID = deviceId

        if fixedID.count > UUIDCount {
            return UUID()
        }

        while fixedID.count < UUIDCount {
            fixedID += "0"
        }

        // C4CE3D2B-EAFD-40C0-9684-E6E4C34173F4
        let cropCounts: [Int] = [8, 4, 4, 4, 12]
        var resultValue = ""

        for (index, value) in cropCounts.enumerated() {
            resultValue += fixedID.prefix(value)
            if fixedID.count > value {
                fixedID.removeFirst(value)
            }

            if index != (cropCounts.count - 1) {
                resultValue += "-"
            }
        }
        return UUID(uuidString: resultValue) ?? UUID()
    }
    
    // For Scene Delegate
    @objc func didBecomeActiveNotification() {
        // With Listener
        AppsFlyerLib.shared().start(completionHandler: { dictionary, error in
            if let error = error {
                print(error)
                return
            }

            if let dictionary = dictionary {
                print(dictionary)
                return
            }
        })

        PurchaseConnector.shared().startObservingTransactions()
        
        // Only for ATT
        if #available(iOS 14, *) {
            ATTrackingManager.requestTrackingAuthorization { (status) in
                switch status {
                case .denied:
                    BUDLog("AuthorizationStatus is denied")
                case .notDetermined:
                    BUDLog("AuthorizationStatus is notDetermined")
                case .restricted:
                    BUDLog("AuthorizationStatus is restricted")
                case .authorized:
                    BUDLog("AuthorizationStatus is authorized")
                @unknown default:
                    BUDLog("Invalid authorization status")
                }
            }
        }
    }
    
}

// MARK: - Custom Protocol (PurchaseRevenueDelegate)

extension StatisticManage: PurchaseRevenueDataSource, PurchaseRevenueDelegate {
    
    func didReceivePurchaseRevenueValidationInfo(_ validationInfo: [AnyHashable : Any]?, error: Error?) {
        BUDLog("PurchaseRevenueDelegate: \(String(describing: validationInfo))")
        BUDLog("PurchaseRevenueDelegate: \(String(describing: error))")
        // process validationInfo here
    }
    
//    func purchaseRevenueAdditionalParameters(for products: Set<SKProduct>, transactions: Set<SKPaymentTransaction>?) -> [AnyHashable : Any]? {
//        // Add additional parameters for SKTransactions here.
//        return ["additionalParameters":["param1":"value1", "param2":"value2"]];
//    }
}

	/// 网络环境类型
 enum BUDNetworkEnvironment {
		 case development    // 开发环境
		 case staging        // 测试环境
		 case production     // 生产环境
		 case local          // 本地环境
		 
		 var baseURL: String {
				 switch self {
				 case .development:
						 return "https://ai-portria-api-test.budcreate.xyz"
				 case .staging:
						 return "https://ai-portria-api-test.budcreate.xyz"
				 case .production:
						 return "https://ai-portria-api.budcreate.xyz"
				 case .local:
						 return "http://10.10.0.206:8000"
				 }
		 }
 }
