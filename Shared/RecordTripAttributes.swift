//
//  RecordTripAttributes.swift
//  Pathy
//
//  Created by liujie on 2026/7/31.
//

import Foundation
import ActivityKit

/// 记录行程 Live Activity 的数据契约（App 与 WidgetExtension 双 target 共用）
@available(iOS 16.1, *)
struct RecordTripAttributes: ActivityAttributes {

	struct ContentState: Codable, Hashable {

		/// 等效开始时刻（已扣除累计暂停时长），系统据此自绘跳动计时
		var timerAnchor: Date

		/// 暂停时刻；nil = 行驶中
		var pausedAt: Date?

		/// 累计距离（米）
		var distance: Double

		/// 当前实时速度（米/秒）
		var currentSpeed: Double

		/// 是否使用英里制（扩展读不到 Defaults[.user]，随 state 下发）
		var useMiles: Bool

		/// 本次推送时刻；内容过期后据此把计时冻结在最后一次已知数值
		var updatedAt: Date
	}

	/// 行程名（如 Morning drive）
	var tripName: String
}

// MARK: - 展示格式化

@available(iOS 16.1, *)
extension RecordTripAttributes.ContentState {

	/// Live Activity 最长存活 8 小时，计时区间取到上限即可
	private static let maximumDuration: TimeInterval = 8 * 3600

	/// 换算因子与 ActivityRecordingStatsView 保持一致
	private static let metersPerMile: Double = 1609.34
	private static let metersPerKilometer: Double = 1000
	private static let mphPerMps: Double = 2.237
	private static let kmhPerMps: Double = 3.6

	var isPaused: Bool {
		pausedAt != nil
	}

	/// 系统自绘计时用的区间（下界为等效开始时刻）
	var timerRange: ClosedRange<Date> {
		timerAnchor...timerAnchor.addingTimeInterval(Self.maximumDuration)
	}

	var distanceValue: String {
		let divisor = useMiles ? Self.metersPerMile : Self.metersPerKilometer
		return String(format: "%.1f", distance / divisor)
	}

	var distanceLabel: String {
		useMiles ? "Distance(mi)" : "Distance(km)"
	}

	var speedValue: String {
		let factor = useMiles ? Self.mphPerMps : Self.kmhPerMps
		return String(format: "%.1f", currentSpeed * factor)
	}

	var speedLabel: String {
		useMiles ? "Speed(mph)" : "Speed(km/h)"
	}
}
