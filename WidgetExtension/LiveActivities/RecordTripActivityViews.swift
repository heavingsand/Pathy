//
//  RecordTripActivityViews.swift
//  WidgetExtension
//
//  Created by liujie on 2026/7/31.
//

import SwiftUI
import WidgetKit

// MARK: - 配色与字体

@available(iOS 16.2, *)
enum RecordTripActivityStyle {

	/// 项目标准紫渐变的两端（#778EFE → #6665F1）
	private static let accentStart = Color(red: 0x77 / 255, green: 0x8E / 255, blue: 0xFE / 255)
	private static let accentEnd = Color(red: 0x66 / 255, green: 0x65 / 255, blue: 0xF1 / 255)

	/// 暂停态标题的紫色渐变
	static let accentGradient = LinearGradient(
		colors: [accentStart, accentEnd],
		startPoint: .leading,
		endPoint: .trailing
	)

	/// 灵动岛描边着色（只接受单色，取渐变末端）
	static let accentColor = accentEnd

	/// 标题与单位标签的次要灰（#9E9EA6）
	static let secondaryColor = Color(red: 0x9E / 255, green: 0x9E / 255, blue: 0xA6 / 255)

	// MARK: 字体
	//
	// 设计稿使用 Inter（Google Fonts 可变字重版本，随 WidgetExtension 打包）。
	// App target 用的是 Avenir，两边不共用，故不走 .bud 字体扩展。

	/// 顶部标题：Inter Bold 17
	static let titleFont = Font.custom(fontFamily, size: 17).weight(.bold)

	/// 数据区数值：Inter Black 26
	static let valueFont = Font.custom(fontFamily, size: 26).weight(.black)

	/// 数据区单位标签：Inter Medium 11
	static let labelFont = Font.custom(fontFamily, size: 11).weight(.medium)

	private static let fontFamily = "Inter"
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
			.font(RecordTripActivityStyle.titleFont)
			// 暂停态标题是渐变填充，行驶态是纯灰
			.foregroundStyle(
				isFrozen
					? AnyShapeStyle(RecordTripActivityStyle.accentGradient)
					: AnyShapeStyle(RecordTripActivityStyle.secondaryColor)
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

/// 跳动计时：由系统按墙上时钟自绘，App 无需逐秒推送
///
/// 自更新的计时文本（`Text(timerInterval:)` 与 `Text(_:style:.timer)` 都一样）不按当前值排版，
/// 而是为「可能显示的最宽取值」预留宽度——系统不可能每秒重排界面。这份多余宽度有两个副作用：
/// 灵动岛 compact 态会被拉长；数据行里计时列会挤占另两列的空间，把数值挤到触发
/// `minimumScaleFactor` 缩小，看起来像换了字体。
///
/// 所以用等宽占位文字撑出与实际渲染一致的布局宽度、计时叠在上面绘制：
/// 宽度跟随字体与位数，而不是硬编码点数。
@available(iOS 16.2, *)
struct RecordTripTimerText: View {

	/// 系统自绘计时的区间，只在开始/恢复时变化（锚点回退）
	let timerRange: ClosedRange<Date>

	/// 计时冻结时刻（暂停/内容过期），nil = 行驶中；只在暂停/恢复时变化
	let pauseDate: Date?

	/// 超过 1 小时是否补上小时位（数据行为 true，灵动岛 compact 空间紧张为 false）
	var showsHours: Bool = true

	var body: some View {
		Text(sizingText)
			.monospacedDigit()
			.hidden()
			.overlay {
				Text(
					timerInterval: timerRange,
					pauseTime: pauseDate,
					countsDown: false,
					showsHours: showsHours
				)
				.monospacedDigit()
			}
	}

	/// 占位文字与计时实际渲染的位数保持一致
	///
	/// 不显示小时位时分钟会一直往上涨，超过 99 分钟要多留一位。
	private var sizingText: String {
		let elapsed = max(0, (pauseDate ?? Date()).timeIntervalSince(timerRange.lowerBound))
		if showsHours, elapsed >= 3600 {
			return "0:00:00"
		}
		return Int(elapsed / 60) >= 100 ? "000:00" : "00:00"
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
				RecordTripTimerText(
					timerRange: state.timerRange,
					pauseDate: state.freezeDate(isStale: isStale)
				)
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
///
/// 数值**不要**加 `minimumScaleFactor`：灵动岛展开区比锁屏卡片略窄，一旦加上，26pt 的数值会被
/// 整行一起缩到 ~18pt，而标题和标签不缩，看起来就像灵动岛换了另一套字体。去掉之后两处渲染
/// 完全一致；实际取值（时:分:秒、一位小数的距离/速度）在最窄的列里也放得下。
@available(iOS 16.2, *)
private struct RecordTripMetric<Value: View>: View {

	let label: String
	@ViewBuilder let value: () -> Value

	var body: some View {
		VStack(spacing: 4) {
			value()
				.font(RecordTripActivityStyle.valueFont)
				.foregroundColor(.white)
				.lineLimit(1)
				.frame(maxWidth: .infinity)
			Text(label)
				.font(RecordTripActivityStyle.labelFont)
				.foregroundColor(RecordTripActivityStyle.secondaryColor)
				.lineLimit(1)
				.frame(maxWidth: .infinity)
		}
		.multilineTextAlignment(.center)
	}
}
