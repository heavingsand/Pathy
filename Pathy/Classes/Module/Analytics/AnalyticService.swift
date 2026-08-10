//
//  AnalyticService.swift
//  Voca
//
//  Created by liujie on 2026/3/26.
//

import Foundation
import AppTrackingTransparency
import ThinkingSDK
import Defaults

@MainActor final class AnalyticService {
	private init() {}
	static let shared = AnalyticService()

	// MARK: - Identity

	var deviceID: String {
		AnalysisEnvironment.deviceID
	}

	var userID: String {
		TDService.shared.userID
	}

	// MARK: - Lifecycle

	public func configure() {
		// 数数
		TDService.shared.configure()
		// AppsFlyer
		AppsFlyerService.shared.initSdk()

		// 已登录用户自动关联 uid（兼容旧版本升级场景）
		if let uid = Defaults[.user]?.id {
			login(uid: uid)
		}
	}

	public func start() {
		AppsFlyerService.shared.start()
	}

	public func login(uid: String) {
		TDService.shared.login(uid: uid)
		AppsFlyerService.shared.setAccount(id: uid)
	}

	public func logout() {
		_ = TDService.shared.logout()
		AppsFlyerService.shared.setAccount(id: nil)
	}

	// MARK: - Track

	public func track(event: TDService.Event, parameters: [String: Any]? = nil) {
		TDService.shared.track(event: event, parameters: parameters)
		trackAppsFlyerIfNeeded(event: event, parameters: parameters)
//		GEService.shared.track(event: event.rawValue, parameters: parameters)
//		JLAttributionService.shared.track(event: event.rawValue, parameters: parameters)
	}

	/// 数数事件 → AppsFlyer 事件映射，仅白名单内事件双写 AF
	private func trackAppsFlyerIfNeeded(event: TDService.Event, parameters: [String: Any]?) {
		let afEvent: AppsFlyerService.EventName?
		switch event {
		case .landingPageView: afEvent = .landingPageView
		case .paywallView:     afEvent = .subscribePageView
		case .topUpSuccess:    afEvent = .subscribeEvent
		case .enterLobby:      afEvent = .enterLobby
		default:               afEvent = nil
		}
		guard let afEvent else { return }
		var params = parameters
		if afEvent == .subscribeEvent {
			// 仅订阅成功事件需要 app_name，其余事件无参数
			params?["app_name"] = "pathy"
		}
		AppsFlyerService.shared.track(event: afEvent, parameters: params)
	}

	public func track(event: String, parameters: [String: Any]? = nil) {
		TDService.shared.track(event: event, parameters: parameters)
//		GEService.shared.track(event: event, parameters: parameters)
//		JLAttributionService.shared.track(event: event, parameters: parameters)
	}

	// MARK: - ATT

	/// 请求 ATT 授权。已决定过（同意 / 拒绝）时系统不再弹窗，直接返回当前状态
	/// - Note: 必须在 App 处于 foregroundActive 时调用，否则系统不弹窗、直接返回 .denied
	@discardableResult
	public func requestForATTAuthorization() async -> ATTrackingManager.AuthorizationStatus {
		let status = await ATTrackingManager.requestTrackingAuthorization()
		Logger.info("[Analytics] ATT authorization status: \(status)")
		// ATT 授权通过后，允许巨量 SDK 采集 IDFA（默认关闭）
//		if status == .authorized {
//			JLAttributionService.shared.enableIDFA()
//		}
		return status
	}
}
