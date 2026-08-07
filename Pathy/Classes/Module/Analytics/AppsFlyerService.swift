//import AIStoreHelper
//import AppsFlyerLib
//import PurchaseConnector
import UIKit
//
//final class AppsFlyerService: NSObject {
//
//	// MARK: - Properties
//	// MARK: -
//	public static let shared = AppsFlyerService()
//
//	// MARK: - LifeCycle
//	private override init() {
//		super.init()
//	}
//
//	// MARK: -
//
//	public func start() {
//		///  先start AppsFlyerLib，再start PurchaseConnector
//		AppsFlyerLib.shared().start()
//		PurchaseConnector.shared().startObservingTransactions()
//		#if DEBUG
//			PurchaseConnector.shared().isSandbox = AnalysisEnvironment.isSandbox
//		#endif
//	}
//
//	/// appsflay SDK 初始化
//	public func initSdk() {
//		//  Set isDebug to true to see AppsFlyer debug logs
//		#if DEBUG
//			AppsFlyerLib.shared().isDebug = true
//		#endif
//		AppsFlyerLib.shared().appsFlyerDevKey = "xtM8JoUoGupCrEhqjL3ntf"
//		AppsFlyerLib.shared().appleAppID = "6757840216"
//		AppsFlyerLib.shared().waitForATTUserAuthorization(timeoutInterval: 120)
//		AppsFlyerLib.shared().delegate = self
//
//		PurchaseConnector.shared().purchaseRevenueDelegate = self
//		PurchaseConnector.shared().purchaseRevenueDataSource = self
//		/// 启用自动续订订阅和应用内购买的自动记录。
//		PurchaseConnector.shared().autoLogPurchaseRevenue = [
//			.autoRenewableSubscriptions, .inAppPurchases,
//		]
//		PurchaseConnector.shared().setStoreKitVersion(.SK2)
//	}
//
//	private func startAppsFlySDK() {
//		///  先start AppsFlyerLib，再start PurchaseConnector
//		AppsFlyerLib.shared().start()
//		PurchaseConnector.shared().startObservingTransactions()
//		#if DEBUG
//			PurchaseConnector.shared().isSandbox = AnalysisEnvironment.isSandbox
//		#endif
//	}
//
//	// MARK: - OverRide
//	// MARK: -
//
//	// MARK: - Action
//	// MARK: -
//
//	// MARK: - Private Method
//	// MARK: -
//
//	// MARK: - Public Method
//	// MARK: -
//	public func setAccount(id: String?) {
//		AppsFlyerLib.shared().customerUserID = id
//	}
//
//	// MARK: - Report
//
//	public func reportForPurchaseSuccess(
//		_ info: [String: Any]
//	) {
//		AppsFlyerLib.shared().logEvent(
//			EventName.purchaseSuccessed.rawValue,
//			withValues: info
//		)
//	}
//
//	/// 进入登录页
//	public func reportForOnLoginPage() {
//		AppsFlyerLib.shared().logEvent(
//			EventName.onLoginPage.rawValue,
//			withValues: [:]
//		)
//	}
//
//	/// 进入落地页
//	public func reportForOnLandingPage() {
//		AppsFlyerLib.shared().logEvent(
//			EventName.onLandingPage.rawValue,
//			withValues: [:]
//		)
//	}
//
//	/// 进入首页
//	public func reportForEntryLobbyPage() {
//		AppsFlyerLib.shared().logEvent(
//			EventName.enterLobby.rawValue,
//			withValues: [:]
//		)
//	}
//
//	/// 登录成功
//	public func reportForSignupSuccessed() {
//		AppsFlyerLib.shared().logEvent(
//			EventName.signupSuccessed.rawValue,
//			withValues: nil
//		)
//	}
//
//	/// 到订阅界面
//	public func reportForOnSubscribePage() {
//		AppsFlyerLib.shared().logEvent(
//			EventName.onSubscribePage.rawValue,
//			withValues: nil
//		)
//	}
//
//	/// 到折扣界面
//	public func reportForOnOneTimeOfferPage() {
//		AppsFlyerLib.shared().logEvent(
//			EventName.offerPageView.rawValue,
//			withValues: nil
//		)
//	}
//
//	// MARK: - Notification
//	// MARK: -
//
//}
//
//// MARK: - AppsFlyerLibDelegate
//extension AppsFlyerService: AppsFlyerLibDelegate {
//
//	func onConversionDataSuccess(_ conversionInfo: [AnyHashable: Any]) {
//
//	}
//
//	func onConversionDataFail(_ error: any Error) {
//
//	}
//}
//
//// MARK: - PurchaseRevenueDataSource
//extension AppsFlyerService: PurchaseRevenueDataSource {
//
//}
//
//// MARK: - PurchaseRevenueDelegate
//extension AppsFlyerService: PurchaseRevenueDelegate {
//	func didReceivePurchaseRevenueValidationInfo(
//		_ validationInfo: [AnyHashable: Any]?,
//		error: (any Error)?
//	) {
//
//	}
//}
//
//// MARK: - Extension
//// MARK: - EventKey & Key Field
//extension AppsFlyerService {
//	private enum EventName: String {
//		case onLandingPage = "af_landing_page_view"
//		case onLoginPage = "af_login_page_view"
//		case enterLobby = "af_enter_lobby"
//		case loginSuccessed = "af_login_success"
//		case signupSuccessed = "af_signup_success"
//		case onSubscribePage = "af_subscribe_page_view"
//		case purchaseSuccessed = "af_top_up_success"
//		case offerPageView = "af_offer_page_view"
//	}
//
//	private enum EventFieldKey: String {
//		/// 0.0/9.99/29.99 , 如果是trial或者cancel 这个数应该是0美元单位
//		case price = "price"
//
//		/// month/year
//		case plan = "plan"
//		case isTrial = "isTrial"
//	}
//
//}
//
//// MARK: - Extension
//// MARK: - EventValue
//extension AppsFlyerService {
//	/// 订阅类型
//	private enum SubscriptionPlanValue: String {
//		case month
//		case year
//		case week
//	}
//}
