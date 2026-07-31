//
//  RecordTripLiveActivity.swift
//  WidgetExtension
//
//  Created by liujie on 2026/7/31.
//

import ActivityKit
import WidgetKit
import SwiftUI

/// 记录行程的 Live Activity（锁屏卡片 + 灵动岛）
@available(iOS 16.2, *)
struct RecordTripLiveActivity: Widget {

	var body: some WidgetConfiguration {
		ActivityConfiguration(for: RecordTripAttributes.self) { context in
			// 锁屏卡片 / 不支持灵动岛设备上的横幅：与展开态复用同一套渲染
			RecordTripActivityCard(
				tripName: context.attributes.tripName,
				state: context.state,
				isStale: context.isStale
			)
			.padding(.horizontal, 16)
			.padding(.vertical, 14)
			.frame(maxWidth: .infinity)
			// 卡片自带深色底：只靠 activityBackgroundTint 在浅色外观下会变成白底白字
			.background(Self.cardBackgroundColor)
			.activityBackgroundTint(Self.cardBackgroundColor)
			.activitySystemActionForegroundColor(.white)

		} dynamicIsland: { context in
			DynamicIsland {
				// 展开态整体放 .bottom 区，拿到全宽后自行排版
				DynamicIslandExpandedRegion(.bottom) {
					RecordTripActivityCard(
						tripName: context.attributes.tripName,
						state: context.state,
						isStale: context.isStale
					)
				}
			} compactLeading: {
				appIcon
			} compactTrailing: {
				// 行驶中显示跳动计时（分:秒），暂停显示静态暂停图标
				if context.state.isPaused {
					pausedIcon
				} else {
					Text(
						timerInterval: context.state.timerRange,
						pauseTime: context.isStale ? context.state.updatedAt : nil,
						countsDown: false,
						showsHours: false
					)
					.monospacedDigit()
					.frame(width: 50)
				}
			} minimal: {
				appIcon
			}
			.keylineTint(Color(red: 0.400, green: 0.400, blue: 0.945))
		}
	}

	// MARK: - Subviews

	/// 锁屏卡片底色（灵动岛展开态由系统提供黑底，无需设置）
	private static let cardBackgroundColor = Color(white: 0.08)

	private var appIcon: some View {
		Image("record-trip-app-icon")
			.resizable()
			.frame(width: 18, height: 18)
	}

	private var pausedIcon: some View {
		Image("record-trip-paused")
			.resizable()
			.frame(width: 18, height: 18)
	}
}

// MARK: - Previews

@available(iOS 16.2, *)
extension RecordTripAttributes {

	fileprivate static var preview: RecordTripAttributes {
		RecordTripAttributes(tripName: "Morning drive")
	}
}

@available(iOS 16.2, *)
extension RecordTripAttributes.ContentState {

	/// 行驶中：12:34 / 8.4 km / 62.0 km/h
	fileprivate static var driving: RecordTripAttributes.ContentState {
		RecordTripAttributes.ContentState(
			timerAnchor: Date(timeIntervalSinceNow: -754),
			pausedAt: nil,
			distance: 8_400,
			currentSpeed: 62.0 / 3.6,
			useMiles: false,
			updatedAt: Date()
		)
	}

	/// 已暂停：数值冻结在暂停时刻
	fileprivate static var paused: RecordTripAttributes.ContentState {
		RecordTripAttributes.ContentState(
			timerAnchor: Date(timeIntervalSinceNow: -754),
			pausedAt: Date(),
			distance: 8_400,
			currentSpeed: 62.0 / 3.6,
			useMiles: false,
			updatedAt: Date()
		)
	}
}

@available(iOS 17.0, *)
#Preview("Lock Screen", as: .content, using: RecordTripAttributes.preview) {
	RecordTripLiveActivity()
} contentStates: {
	RecordTripAttributes.ContentState.driving
	RecordTripAttributes.ContentState.paused
}

@available(iOS 17.0, *)
#Preview("Expanded", as: .dynamicIsland(.expanded), using: RecordTripAttributes.preview) {
	RecordTripLiveActivity()
} contentStates: {
	RecordTripAttributes.ContentState.driving
	RecordTripAttributes.ContentState.paused
}

@available(iOS 17.0, *)
#Preview("Expanded Paused", as: .dynamicIsland(.expanded), using: RecordTripAttributes.preview) {
	RecordTripLiveActivity()
} contentStates: {
	RecordTripAttributes.ContentState.paused
}

@available(iOS 17.0, *)
#Preview("Compact", as: .dynamicIsland(.compact), using: RecordTripAttributes.preview) {
	RecordTripLiveActivity()
} contentStates: {
	RecordTripAttributes.ContentState.driving
	RecordTripAttributes.ContentState.paused
}
