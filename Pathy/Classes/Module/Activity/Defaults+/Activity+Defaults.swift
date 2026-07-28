//
//  Activity+Defaults.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import Foundation
import Defaults

nonisolated extension Defaults.Keys {

	/// 上次选择的生成行程起点（按登录用户隔离，切号互不串）
	static var generateTripStartPlace: Defaults.Key<SearchPlace?> {
		userScoped("generateTripStartPlace")
	}

	/// 上次选择的生成行程终点（按登录用户隔离）
	static var generateTripEndPlace: Defaults.Key<SearchPlace?> {
		userScoped("generateTripEndPlace")
	}
}
