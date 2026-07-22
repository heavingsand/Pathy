//
//  TrackPlaybackViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import SnapKit
import UIKit

/// 轨迹回放页（占位）：后续消费 `viewModel.clSegments`，按 `TrackPoint.timestamp`
/// 驱动 `TrackingMapView` 逐点回放。当前仅占位，验证入口与路由链路。
final class TrackPlaybackViewController: BUDViewController {

	// MARK: - Properties

	private let activityId: String
	/// 详情页透传的活动数据（含已解码的 clSegments）；deeplink 无 ctx 时为 nil，后续按 id 兜底
	private let viewModel: ActivityDetailViewModel?

	private lazy var placeholderLabel = UILabel().then {
		$0.text = "Track Playback"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = .textPrimary
		$0.textAlignment = .center
	}

	// MARK: - Initialization

	init(activityId: String, viewModel: ActivityDetailViewModel?) {
		self.activityId = activityId
		self.viewModel = viewModel
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		view.addSubview(placeholderLabel)
	}

	private func layoutSubviews() {
		placeholderLabel.snp.makeConstraints { make in
			make.center.equalToSuperview()
			make.leading.trailing.equalToSuperview().inset(24)
		}
	}

	private func configure() {
		view.backgroundColor = .white
		navBar.setBackImage("nav_back_bordered", style: .bordered)
	}
}
