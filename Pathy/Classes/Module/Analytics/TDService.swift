//
//  TDService.swift
//  CloudFocus
//
//  Created by liujie on 2025/11/21.
//

import Defaults
import ThinkingSDK
import UIKit

/// https://docs-v2.thinkingdata.cn/?version=latest&code=ios_sdk_installation&lan=zh-C
///

/// 数数埋点
nonisolated public final class TDService: Sendable {
	private init() {}

	static let shared = TDService()

	private var deviceID: String {
		AnalysisEnvironment.deviceID
	}
	
	public var userID: String {
		TDAnalytics.getAccountId()
	}
    
    public var distinctId: String {
        TDAnalytics.getDistinctId()
    }

    /// 数数 SDK 生成的设备 ID（#device_id）
    public var sdkDeviceID: String {
        TDAnalytics.getDeviceId()
    }
	
	public func configure() {
		let thinkingAppID = "83df419ff2a944d7a32cf9af614446d0"
		let config = TDConfig(
			appId: thinkingAppID,
			serverUrl: "https://global-receiver-ta.thinkingdata.cn"
		)
		#if DEBUG
			if Defaults[.analysisServiceDebug] {
				config.mode = .debug
			}
		#endif
		TDAnalytics.start(with: config)
		// 访客 ID 固定为 Keychain 设备 ID：跨卸载重装稳定，且与匿名登录的 deviceId 同源，
		// 保证登录前事件（如落地页曝光）重装后仍能归入同一账号
		TDAnalytics.setDistinctId(deviceID)
		let autoTrack: TDAutoTrackEventType = [
			.appStart, .appEnd, .appInstall,
		]
		TDAnalytics.enableAutoTrack(autoTrack)
	}

	func track(event: String, parameters: [String: Any]?) {
		self._track(event: event, parameters: parameters)
	}

	func track(event: Event, parameters: [String: Any]? = nil) {
		track(event: event.rawValue, parameters: parameters)
	}

	func login(uid: String) {
		TDAnalytics.login(uid)
	}

	func logout() -> String {
		TDAnalytics.logout()
		let timeInterval: TimeInterval = Date().timeIntervalSince1970
		let now = UInt64(round(timeInterval * 1000))
		TDAnalytics.setDistinctId(deviceID + "_\(now)")
		return TDAnalytics.getDistinctId()
	}

	private func _track(event: String, parameters: [String: Any]?) {
		#if DEBUG
			prettyPrintTrack(event: event, properties: parameters ?? [:])
		#endif
		var params = defaultParams
		if let parameters {
			for (k, v) in parameters { params[k] = v }
		}
		TDAnalytics.track(event, properties: params)
	}
	private func prettyPrintTrack(event: String, properties: [String: Any]) {
		#if DEBUG  // 只在 Debug 环境打印，避免线上太吵
			let totalWidth = 60
			var logInfo: [String] = []
			// 顶部横线
			let line = String(repeating: "=", count: totalWidth)

			// 标题内容：包含事件名
			let titleText = " TRACK: \(event) "
			let titlePadding = max((totalWidth - titleText.count) / 2, 0)
			let titleLine =
				String(repeating: " ", count: titlePadding)
				+ titleText
				+ String(
					repeating: " ",
					count: max(totalWidth - titlePadding - titleText.count, 0)
				)
			logInfo.append("\n" + line)

			logInfo.append(titleLine)
			logInfo.append(line)

			// 计算最长的 key，用来对齐冒号
			let keys = Array(properties.keys)
			let maxKeyLength = keys.map { $0.count }.max() ?? 0

			// 按 key 排序输出，看起来更整齐
			for key in keys.sorted() {
				let value = properties[key] ?? "nil"
				let keyPadding = String(repeating: " ", count: maxKeyLength - key.count)

				// 形如： user_id   :  12345
				logInfo.append("\(key)\(keyPadding) :  \(value)")
			}
			if !properties.isEmpty {
				logInfo.append(line + "\n")
			}
			Logger.info("\(logInfo.joined(separator: "\n"))")
		#endif
	}

	private var defaultParams: [String: Any] {
		[
			"app_name": "pathy",
			"bundle_id": AnalysisEnvironment.bundleID,
			"platform": "IOS",
			"client_version": AnalysisEnvironment.appVersion,
			"channel": "appstore",
			"environment": AnalysisEnvironment.environment,
			"is_anchor": SubscriptionManager.isExpert,
		]
	}

	
}

extension TDService {
	public enum Event: String {
		/// 落地页
		case landingPageView = "landing_page_view"
		/// 订阅页
		case paywallView = "subscribe_page_view"
		/// 订阅成功
		case topUpSuccess = "TOP_UP_SUCCESS"
		/// 进入首页
		case enterLobby = "enter_lobby"
		/// 折扣页
		case offerPageView = "Offer_Page_View"
		/// 选择学习语言
		case selectLanguage = "Select_Language"
	}
}
