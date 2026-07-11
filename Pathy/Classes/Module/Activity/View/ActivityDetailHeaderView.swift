//
//  ActivityDetailHeaderView.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import QuickLayout
import UIKit

/// 活动详情面板头部：标题 + Distance / Time / Average Speed 三列
@QuickLayout
final class ActivityDetailHeaderView: UIView {

	// MARK: - Properties

	private let titleLabel = UILabel().then {
		$0.font = .bud.black(size: 16)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private let distanceCaptionLabel = ActivityDetailHeaderView.makeCaptionLabel("Distance")
	private let distanceValueLabel = ActivityDetailHeaderView.makeValueLabel()
	private let timeCaptionLabel = ActivityDetailHeaderView.makeCaptionLabel("Time")
	private let timeValueLabel = ActivityDetailHeaderView.makeValueLabel()
	private let speedCaptionLabel = ActivityDetailHeaderView.makeCaptionLabel("Average Speed")
	private let speedValueLabel = ActivityDetailHeaderView.makeValueLabel()

	var body: Layout {
		// 尾部 Spacer 撑满整行宽度，保证内容靠左（根节点为固有宽度时默认居中）
		HStack(spacing: 0) {
			VStack(alignment: .leading, spacing: 10) {
				titleLabel
				HStack(alignment: .top, spacing: 25) {
					VStack(alignment: .leading, spacing: 4) {
						distanceCaptionLabel
						distanceValueLabel
					}
					VStack(alignment: .leading, spacing: 4) {
						timeCaptionLabel
						timeValueLabel
					}
					VStack(alignment: .leading, spacing: 4) {
						speedCaptionLabel
						speedValueLabel
					}
				}
			}
			Spacer()
		}
		.padding(.horizontal, 18)
	}

	override var intrinsicContentSize: CGSize {
		let size = sizeThatFits(UIView.layoutFittingExpandedSize)
		return CGSize(width: UIView.noIntrinsicMetric, height: size.height)
	}

	// MARK: - Public

	func configure(viewModel: ActivityDetailViewModel) {
		titleLabel.text = viewModel.title
		distanceValueLabel.text = viewModel.formattedDistance
		timeValueLabel.text = viewModel.formattedDuration
		speedValueLabel.text = viewModel.formattedAverageSpeed
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}

	// MARK: - Private

	private static func makeCaptionLabel(_ text: String) -> UILabel {
		UILabel().then {
			$0.text = text
			$0.font = .bud.roman(size: 10)
			$0.textColor = UIColor(hexString: "#43423F")
		}
	}

	private static func makeValueLabel() -> UILabel {
		UILabel().then {
			$0.font = .bud.black(size: 16)
			$0.textColor = UIColor(hexString: "#212121")
		}
	}
}
