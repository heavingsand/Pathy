//
//  ActivityShareCardStyle.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Foundation

/// 分享卡片样式（与设计稿五种版式一一对应，rawValue 即分页顺序）
enum ActivityShareCardStyle: Int, CaseIterable {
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
	var needsMapImage: Bool { self == .map }
}
