//
//  Router+Map.swift
//  Pathy
//
//  Created by liujie on 2026/8/7.
//

import BUDRouterKit
import UIKit

extension Router {
	func registerMapRoutes() {
		register(path: "map/selectTrips") { _, _ in
			let vc = SelectTripsViewController()
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		// 勾选行程 + 取消勾选回调通过 ctx 透传（回调用于同步 Select trips 的勾选态）
		register(path: "map/videoEditContent") { _, ctx in
			guard let context = ctx as? EditVideoContentContext else { return nil }
			let vc = EditVideoContentViewController(context: context)
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		register(path: "map/videoCreating") { _, ctx in
			let context = ctx as? CreatingVideoViewController.Context ?? .init()
			let vc = CreatingVideoViewController(context: context)
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		register(path: "map/videoPlayer") { _, ctx in
			guard let record = ctx as? TripVideoRecord else { return nil }
			let vc = VideoPlayerViewController(record: record)
			vc.BUD.setDisableNavigationBackGesture()
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		register(path: "map/videoHistory") { _, _ in
			let vc = VideoHistoryViewController()
			vc.BUD.setTransitionStyle(.push)
			return vc
		}
	}
}
