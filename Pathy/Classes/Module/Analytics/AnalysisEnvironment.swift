//
//  AnalysisEnvironment.swift
//  Voca
//
//  Created by liujie on 2026/3/26.
//

import Foundation
import ThinkingSDK

nonisolated enum AnalysisEnvironment {
	static let bundleID = Bundle.main.bundleIdentifier ?? ""
	static let appVersion = {
		let info = Bundle.main.infoDictionary
		return info?["CFBundleShortVersionString"] as? String ?? ""  // 例如 "1.2.3"
	}()
	static var deviceID: String {
		DeviceService.deviceId
	}
	@MainActor static let osVersion =
		"\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
	static let isSandbox: Bool = {
		#if targetEnvironment(simulator)
			return true
		#elseif DEBUG
			return true
		#else
			if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
				return true
			}
			return false
		#endif
	}()
	static let environment: String = isSandbox ? "sandbox" : "production"
}
