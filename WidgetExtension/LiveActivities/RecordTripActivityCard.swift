//
//  RecordTripActivityCard.swift
//  WidgetExtension
//
//  Created by liujie on 2026/7/31.
//

import SwiftUI
import WidgetKit

/// 记录行程卡片：锁屏卡片与灵动岛展开态复用同一套渲染
@available(iOS 16.2, *)
struct RecordTripActivityCard: View {

	/// 行程名（如 Morning drive）
	let tripName: String

	/// 动态内容
	let state: RecordTripAttributes.ContentState

	/// 内容是否已过期（App 被系统杀死后停止推送，冻结数值避免展示假计时）
	let isStale: Bool

	var body: some View {
		VStack(spacing: 12) {
			titleRow
			metricsRow
		}
	}

	// MARK: - Subviews

	/// 标题行：居中标题 + 右上状态图标
	private var titleRow: some View {
		ZStack {
			Text(isFrozen ? "Paused" : tripName)
				.font(.custom("Avenir-Heavy", size: 16))
				.foregroundColor(isFrozen ? Self.accentColor : Self.secondaryColor)
				.lineLimit(1)
			HStack {
				Spacer()
				Image(isFrozen ? "record-trip-paused" : "record-trip-app-icon")
					.resizable()
					.frame(width: 20, height: 20)
			}
		}
	}

	/// 数据行：时间 / 距离 / 实时速度 三等分
	private var metricsRow: some View {
		HStack(alignment: .top, spacing: 0) {
			metric(label: "Time") {
				Text(
					timerInterval: state.timerRange,
					pauseTime: freezeDate,
					countsDown: false,
					showsHours: true
				)
				.monospacedDigit()
			}
			metric(label: state.distanceLabel) {
				Text(state.distanceValue)
			}
			metric(label: state.speedLabel) {
				Text(state.speedValue)
			}
		}
	}

	/// 单个统计项（数值 + 单位标签，两者在列内水平居中对齐）
	///
	/// 数值与标签都撑满列宽再居中：`Text(timerInterval:)` 会按「时:分:秒」的最宽形态预留宽度、
	/// 内容靠前对齐，只靠 VStack 居中会让计时数字明显偏左，与下方标签对不齐。
	private func metric(label: String, @ViewBuilder value: () -> Text) -> some View {
		VStack(spacing: 4) {
			value()
				.font(.custom("Avenir-Heavy", size: 26))
				.foregroundColor(.white)
				.lineLimit(1)
				.minimumScaleFactor(0.7)
				.frame(maxWidth: .infinity)
			Text(label)
				.font(.custom("Avenir-Medium", size: 11))
				.foregroundColor(Self.secondaryColor)
				.lineLimit(1)
				.frame(maxWidth: .infinity)
		}
		.multilineTextAlignment(.center)
	}

	// MARK: - Private

	/// 项目标准紫色（暂停态强调色）
	private static let accentColor = Color(red: 0.400, green: 0.400, blue: 0.945)

	private static let secondaryColor = Color(white: 0.55)

	/// 暂停或已过期都按「冻结」渲染
	private var isFrozen: Bool {
		state.isPaused || isStale
	}

	/// 计时冻结时刻：暂停取暂停时刻，过期取最后一次推送时刻
	private var freezeDate: Date? {
		if let pausedAt = state.pausedAt {
			return pausedAt
		}
		return isStale ? state.updatedAt : nil
	}
}
