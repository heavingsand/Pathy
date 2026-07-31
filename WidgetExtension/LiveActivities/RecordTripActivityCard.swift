//
//  RecordTripActivityCard.swift
//  WidgetExtension
//
//  Created by liujie on 2026/7/31.
//

import SwiftUI
import WidgetKit

/// 锁屏卡片（以及不支持灵动岛设备上的横幅）
///
/// 灵动岛展开态不复用本视图，而是把标题/图标/数据行分别放进各自的
/// `DynamicIslandExpandedRegion`，见 `RecordTripLiveActivity`。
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
			RecordTripMetricsRow(state: state, isStale: isStale)
				.padding(.bottom, 20)
		}
	}

	// MARK: - Subviews

	/// 标题行：右上状态图标 + 居中标题
	private var titleRow: some View {
		VStack {
			HStack {
				Spacer()
				RecordTripStatusIcon(isFrozen: isFrozen)
			}

			RecordTripTitleText(tripName: tripName, isFrozen: isFrozen)
		}
	}

	// MARK: - Private

	private var isFrozen: Bool {
		state.isFrozen(isStale: isStale)
	}
}
