//
//  ActivityShareCardStyle.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Foundation

/// 分享卡片样式（与设计稿版式一一对应，rawValue 即分页顺序）
enum ActivityShareCardStyle: Int, CaseIterable {
	/// 深色渐变 + 居中 header + 2×2 数据
	case darkStats
	/// 深色渐变 + 2×2 数据 + 居中轨迹
	case darkTrack
	/// 地图快照为底 + 左对齐 header + 2×2 数据
	case darkMap
	/// 深色渐变 + 2×2 数据 + 速度面积图
	case darkSpeed
	/// 大轨迹 + 大标题
	case trajectory
	/// 头部 logo + 横向统计
	case stats
	/// 点赞图形 + 纵向统计
	case thumbsUp
	/// 统计 + 轨迹组合
	case combined
	/// 地图快照为底
	case map

	/// 是否需要地图快照作为底图
	var needsMapImage: Bool { self == .map || self == .darkMap }

	/// 是否为深色渐变背景版式
	var hasGradientBackground: Bool {
		switch self {
		case .darkStats, .darkTrack, .darkSpeed: true
		default: false
		}
	}
}
