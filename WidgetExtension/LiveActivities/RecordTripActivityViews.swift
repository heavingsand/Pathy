//
//  RecordTripActivityViews.swift
//  WidgetExtension
//
//  Created by liujie on 2026/7/31.
//

import SwiftUI
import WidgetKit

// MARK: - 配色

@available(iOS 16.2, *)
enum RecordTripActivityStyle {

	/// 项目标准紫色（暂停态强调色）
	static let accentColor = Color(red: 0.400, green: 0.400, blue: 0.945)

	/// 标题与单位标签的次要灰
	static let secondaryColor = Color(white: 0.55)
}

// MARK: - 冻结状态

@available(iOS 16.2, *)
extension RecordTripAttributes.ContentState {

	/// 暂停或内容已过期（App 被系统杀死后停止推送）都按「冻结」渲染
	func isFrozen(isStale: Bool) -> Bool {
		isPaused || isStale
	}

	/// 计时冻结时刻：暂停取暂停时刻，过期取最后一次推送时刻，行驶中为 nil
	func freezeDate(isStale: Bool) -> Date? {
		if let pausedAt {
			return pausedAt
		}
		return isStale ? updatedAt : nil
	}
}

// MARK: - 标题

/// 顶部标题：行驶中显示行程名，暂停显示 Paused（强调色）
@available(iOS 16.2, *)
struct RecordTripTitleText: View {

	let tripName: String
	let isFrozen: Bool

	var body: some View {
		Text(isFrozen ? "Paused" : tripName)
			.font(.system(size: 16, weight: .heavy))
			.foregroundColor(
				isFrozen ? RecordTripActivityStyle.accentColor : RecordTripActivityStyle.secondaryColor
			)
			.lineLimit(1)
	}
}

// MARK: - 状态图标

/// 右上角状态图标：行驶中为 App 图标，暂停为暂停图标
@available(iOS 16.2, *)
struct RecordTripStatusIcon: View {

	let isFrozen: Bool
	var size: CGFloat = 20

	var body: some View {
		Image(isFrozen ? "record-trip-paused" : "record-trip-app-icon")
			.resizable()
			.frame(width: size, height: size)
	}
}

// MARK: - 计时

/// 数据行里的跳动计时：由系统按墙上时钟自绘，App 无需逐秒推送
///
/// 超过 1 小时补上小时位，与计时页 `expandedDuration` 的口径一致。
@available(iOS 16.2, *)
struct RecordTripTimerText: View {

	let state: RecordTripAttributes.ContentState
	let isStale: Bool

	var body: some View {
		Text(
			timerInterval: state.timerRange,
			pauseTime: state.freezeDate(isStale: isStale),
			countsDown: false,
			showsHours: true
		)
		.monospacedDigit()
	}
}

/// 灵动岛 compact 态计时（分:秒）
///
/// 自更新的计时文本（`Text(timerInterval:)` 与 `Text(_:style:.timer)` 都一样）不会按当前值
/// 排版，而是为「可能显示的最宽取值」预留宽度——系统不可能每秒重排灵动岛。所以直接放上去
/// 不加约束，数字右侧会空出一大片，把灵动岛拉得很长。
///
/// 这里用等宽占位文字撑出布局宽度、计时叠在上面绘制：宽度跟随字体与位数，而不是硬编码点数。
@available(iOS 16.2, *)
struct RecordTripCompactTimerText: View {

	let state: RecordTripAttributes.ContentState

	var body: some View {
		Text(sizingText)
			.monospacedDigit()
			.hidden()
			.overlay {
				Text(
					timerInterval: state.timerRange,
					pauseTime: nil,
					countsDown: false,
					showsHours: false
				)
				.monospacedDigit()
			}
	}

	/// 占位文字与计时实际渲染的位数保持一致（不显示小时位，分钟可能超过 99）
	private var sizingText: String {
		let minutes = Int(Date().timeIntervalSince(state.timerAnchor) / 60)
		return minutes >= 100 ? "000:00" : "00:00"
	}
}

// MARK: - 数据行

/// 数据行：时间 / 距离 / 实时速度 三等分
@available(iOS 16.2, *)
struct RecordTripMetricsRow: View {

	let state: RecordTripAttributes.ContentState
	let isStale: Bool

	var body: some View {
		HStack(alignment: .top, spacing: 0) {
			RecordTripMetric(label: "Time") {
				RecordTripTimerText(state: state, isStale: isStale)
			}
			RecordTripMetric(label: state.distanceLabel) {
				Text(state.distanceValue)
			}
			RecordTripMetric(label: state.speedLabel) {
				Text(state.speedValue)
			}
		}
	}
}

/// 单个统计项（数值 + 单位标签，两者在列内水平居中对齐）
///
/// 数值与标签都撑满列宽再居中：`Text(timerInterval:)` 会按「时:分:秒」的最宽形态预留宽度、
/// 内容靠前对齐，只靠 VStack 居中会让计时数字明显偏左，与下方标签对不齐。
@available(iOS 16.2, *)
private struct RecordTripMetric<Value: View>: View {

	let label: String
	@ViewBuilder let value: () -> Value

	var body: some View {
		VStack(spacing: 4) {
			value()
				.font(.system(size: 26, weight: .heavy))
				.foregroundColor(.white)
				.lineLimit(1)
				.minimumScaleFactor(0.7)
				.frame(maxWidth: .infinity)
			Text(label)
				.font(.system(size: 11, weight: .medium))
				.foregroundColor(RecordTripActivityStyle.secondaryColor)
				.lineLimit(1)
				.frame(maxWidth: .infinity)
		}
		.multilineTextAlignment(.center)
	}
}
