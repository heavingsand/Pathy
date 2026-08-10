//
//  AppsFlyerService.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import Foundation
import AppsFlyerLib
import PurchaseConnector

final class AppsFlyerService: NSObject {

	static let shared = AppsFlyerService()

	private override init() {
		super.init()
	}

	// MARK: - Lifecycle

	/// AppsFlyer SDK 初始化，必须早于任何 track 调用
	public func initSdk() {
		#if DEBUG
			AppsFlyerLib.shared().isDebug = true
		#endif
		AppsFlyerLib.shared().appsFlyerDevKey = "xtM8JoUoGupCrEhqjL3ntf"
		AppsFlyerLib.shared().appleAppID = "6752986909"
		// 首个归因请求最多等待 ATT 结果 120s，期间 logEvent 会被 SDK 缓存不丢失
		AppsFlyerLib.shared().waitForATTUserAuthorization(timeoutInterval: 120)
		AppsFlyerLib.shared().delegate = self

		PurchaseConnector.shared().purchaseRevenueDelegate = self
		PurchaseConnector.shared().purchaseRevenueDataSource = self
		// 自动记录自动续订订阅与应用内购买收入
		PurchaseConnector.shared().autoLogPurchaseRevenue = [
			.autoRenewableSubscriptions, .inAppPurchases,
		]
		PurchaseConnector.shared().setStoreKitVersion(.SK2)
	}

	/// 每次 sceneDidBecomeActive 调用（SDK 幂等，用于 session 计数）
	public func start() {
		// 先 start AppsFlyerLib，再 start PurchaseConnector
		AppsFlyerLib.shared().start()
		PurchaseConnector.shared().startObservingTransactions()
		#if DEBUG
			PurchaseConnector.shared().isSandbox = AnalysisEnvironment.isSandbox
		#endif
	}

	public func setAccount(id: String?) {
		AppsFlyerLib.shared().customerUserID = id
	}

	// MARK: - Track

	public func track(event: EventName, parameters: [String: Any]? = nil) {
		AppsFlyerLib.shared().logEvent(event.rawValue, withValues: parameters)
		#if DEBUG
			Logger.info("[Analytics] AppsFlyer logEvent: \(event.rawValue) \(parameters ?? [:])")
		#endif
	}
}

// MARK: - EventName

extension AppsFlyerService {
	public enum EventName: String {
		/// 落地页曝光
		case landingPageView = "af_landing_page_view"
		/// 订阅页曝光
		case subscribePageView = "af_subscribe_page_view"
		/// 订阅成功
		case subscribeEvent = "af_subscribe_event"
		/// 进入首页
		case enterLobby = "af_enter_lobby"
	}
}

// MARK: - AppsFlyerLibDelegate

extension AppsFlyerService: AppsFlyerLibDelegate {

	func onConversionDataSuccess(_ conversionInfo: [AnyHashable: Any]) {
		#if DEBUG
			Logger.info("[Analytics] AppsFlyer conversion data: \(conversionInfo)")
		#endif
	}

	func onConversionDataFail(_ error: any Error) {
		#if DEBUG
			Logger.info("[Analytics] AppsFlyer conversion data fail: \(error)")
		#endif
	}
}

// MARK: - PurchaseRevenueDataSource

extension AppsFlyerService: PurchaseRevenueDataSource {

}

// MARK: - PurchaseRevenueDelegate

extension AppsFlyerService: PurchaseRevenueDelegate {

	func didReceivePurchaseRevenueValidationInfo(
		_ validationInfo: [AnyHashable: Any]?,
		error: (any Error)?
	) {
		#if DEBUG
			Logger.info("[Analytics] AppsFlyer purchase revenue validation: \(validationInfo ?? [:]), error: \(String(describing: error))")
		#endif
	}
}
