//
//  ActivityDetailHeaderView.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import QuickLayout
import UIKit

/// 活动详情面板头部：标题 + 开始时间 + 2×2 数据区
/// （Distance / Time / Average Speed / Top Speed）
@QuickLayout
final class ActivityDetailHeaderView: UIView {

	// MARK: - Properties

	private let titleLabel = UILabel().then {
		$0.font = .bud.black(size: 16)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private let startTimeLabel = UILabel().then {
		$0.font = .bud.roman(size: 12)
		$0.textColor = .black
	}

	private let distanceItem = HeaderStatItemView(caption: "Distance")
	private let timeItem = HeaderStatItemView(caption: "Time")
	private let averageSpeedItem = HeaderStatItemView(caption: "Average Speed")
	private let topSpeedItem = HeaderStatItemView(caption: "Top Speed")

	/// 服务端未返回开始时间时隐藏该行
	private var showsStartTime = false

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			// 尾部 Spacer 撑满整行宽度，保证标题区靠左（根节点为固有宽度时默认居中）
			HStack(spacing: 0) {
				VStack(alignment: .leading, spacing: 8) {
					titleLabel
					if showsStartTime {
						startTimeLabel
					}
				}
				Spacer()
			}
			.padding(.horizontal, 18)
			VStack(spacing: 18) {
				HStack(spacing: 0) {
					distanceItem.frame(maxWidth: .infinity)
					timeItem.frame(maxWidth: .infinity)
				}
				HStack(spacing: 0) {
					averageSpeedItem.frame(maxWidth: .infinity)
					topSpeedItem.frame(maxWidth: .infinity)
				}
			}
			.padding(.top, 15)
			// 两等分列 + 左右 50 内边距 → 列中心 ≈119/256（设计稿 375 宽）
			.padding(.horizontal, 50)
		}
	}

	override var intrinsicContentSize: CGSize {
		let size = sizeThatFits(UIView.layoutFittingExpandedSize)
		return CGSize(width: UIView.noIntrinsicMetric, height: size.height)
	}

	// MARK: - Public

	func configure(viewModel: ActivityDetailViewModel) {
		titleLabel.text = viewModel.title
		startTimeLabel.text = viewModel.formattedStartTime
		showsStartTime = viewModel.formattedStartTime != nil
		distanceItem.value = viewModel.formattedDistance
		timeItem.value = viewModel.formattedDuration
		averageSpeedItem.value = viewModel.formattedAverageSpeed
		topSpeedItem.value = viewModel.formattedTopSpeed
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}
}

/// 单个数据项：caption 在上、值在下，整体居中
@QuickLayout
private final class HeaderStatItemView: UIView {

	var value: String? {
		get { valueLabel.text }
		set { valueLabel.text = newValue }
	}

	private let captionLabel = UILabel().then {
		$0.font = .bud.roman(size: 10)
		$0.textColor = UIColor(hexString: "#43423F")
	}

	private let valueLabel = UILabel().then {
		$0.font = .bud.heavy(size: 16)
		$0.textColor = UIColor(hexString: "#212121")
	}

	init(caption: String) {
		super.init(frame: .zero)
		captionLabel.text = caption
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	var body: Layout {
		VStack(alignment: .center, spacing: 8) {
			captionLabel
			valueLabel
		}
	}
}
