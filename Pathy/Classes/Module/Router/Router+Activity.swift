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
		register(path: "activity/map") { route, _ in
			class MapVC: NavigationController{}
			let vc = MapVC(rootViewController: RecordActivityViewController())
			vc.BUD.setTransitionStyle(.present(.fullScreen))
			return vc
		}

		register(path: "activity/generate") { _, _ in
			let vc = GenerateActivityViewController()
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		// 选中回调通过 ctx 透传，装配收敛在注册处
		register(path: "activity/searchPlace") { _, ctx in
			let vc = SearchPlaceViewController()
			vc.onSelect = ctx as? (SearchPlace) -> Void
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		// 详情数据在控制器内加载（骨架屏过渡），路由只负责构建与转场
		register(path: "activity/detail") { route, _ in
			guard let id = route.parameters["id"], !id.isEmpty else { return nil }
			let automaticallyPresentsShare = route.parameters["automaticallyPresentsShare"] == "true"
			let vc = ActivityDetailViewController(
				activityId: id,
				automaticallyPresentsShare: automaticallyPresentsShare
			)
			vc.BUD.setTransitionStyle(.push)
			return vc
		}

		// 回放数据（activity）通过 ctx 透传，避免二次网络请求；nil 时占位页按 id 兜底
		register(path: "activity/playback") { route, ctx in
			guard let id = route.parameters["id"], !id.isEmpty else { return nil }
			let vc = TrackPlaybackViewController(
				activityId: id,
				viewModel: ctx as? ActivityDetailViewModel
			)
			vc.BUD.setTransitionStyle(.push)
			return vc
		}
	}
}
