//
//  TripLoadMoreFooter.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import MJRefresh
import SnapKit
import UIKit

/// 上拉加载更多 footer：加载中仅展示 LoadingIndicatorView 菊花（无文案），
/// 没有更多数据时整体隐藏（MJRefreshAutoFooter 对 hidden 会同步回收占位高度，不留空白）
final class TripLoadMoreFooter: MJRefreshAutoFooter {

	/// 菊花边长（设计稿原始 37，列表 footer 里缩小展示）
	static let indicatorSide: CGFloat = 24

	private lazy var indicator = LoadingIndicatorView()

	override func prepare() {
		super.prepare()
		addSubview(indicator)
		indicator.snp.makeConstraints { make in
			make.center.equalToSuperview()
			make.width.height.equalTo(Self.indicatorSide)
		}
	}

	override var state: MJRefreshState {
		didSet {
			guard state != oldValue else { return }
			if state == .refreshing {
				indicator.startAnimating()
			} else {
				indicator.stopAnimating()
			}
			// 仅加载中露出菊花，idle 的过量滚动区不显示任何内容
			indicator.isHidden = state != .refreshing
			// MJRefreshAutoFooter 的 setHidden(true) 会把 state 重置回 idle 并回收 insetB，
			// 因此只单向隐藏：若写成 isHidden = (state == .noMoreData)，idle 回调会立刻解除隐藏。
			// 隐藏后 MJRefreshComponent 不再响应滚动（hidden 直接 return），不会被再次触发
			if state == .noMoreData {
				isHidden = true
			}
		}
	}
}
