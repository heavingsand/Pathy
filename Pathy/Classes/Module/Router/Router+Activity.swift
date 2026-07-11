//
//  Router+Activity.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import BUDRouterKit
import UIKit

extension Router {
	func registerActivityRoutes() {
		// 详情数据由 resolver 异步拉取，loading / 失败 toast 由 Router 统一承接
		register(path: "activity/detail") { context in
			try await ActivityService.fetchActivity(
				activityId: context.requiredParameter("id")
			)
		} builder: { (activity: ActivityDetail, _) in
			let vc = ActivityDetailViewController(activity: activity)
			vc.BUD.setTransitionStyle(.push)
			return vc
		}
	}
}
