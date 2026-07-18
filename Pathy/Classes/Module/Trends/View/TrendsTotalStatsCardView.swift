//
//  TrendsTotalStatsCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import Then
import UIKit

// MARK: - TrendsTotalStatsCardView

/// Total Miles 汇总卡片：三列指标（Distance / Time / Average Speed），说明在上、值在下
@QuickLayout
final class TrendsTotalStatsCardView: UIView {

	// MARK: - Types

	struct Stat {
		let label: String
		let value: String
	}

	// MARK: - Subviews

	private let titleLabel = UILabel().then {
		$0.text = "Total Miles"
		$0.font = .bud.heavy(size: 16)
		$0.textColor = .black
	}

	private var statItems: [TrendsStatItemView] = []

	// MARK: - Layout

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			titleLabel
				.padding(.top, 25)
				.padding(.leading, 17)
			HStack(alignment: .top, spacing: 0) {
				for item in statItems {
					item.frame(maxWidth: .infinity, alignment: .leading)
				}
			}
			.padding(.top, 20)
			.padding(.horizontal, 17)
			.padding(.bottom, 25)
		}
	}

	override var intrinsicContentSize: CGSize {
		let size = sizeThatFits(UIView.layoutFittingExpandedSize)
		return CGSize(width: UIView.noIntrinsicMetric, height: size.height)
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		backgroundColor = .white
		layer.cornerRadius = 8
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.05
		layer.shadowOffset = .zero
		layer.shadowRadius = 2
	}

	// MARK: - Public

	func configure(stats: [Stat]) {
		statItems = stats.map { stat in
			TrendsStatItemView().then {
				$0.configure(label: stat.label, value: stat.value)
			}
		}
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}
}

// MARK: - TrendsStatItemView

/// 单列指标：说明（上，灰）+ 值（下，黑粗）
@QuickLayout
final class TrendsStatItemView: UIView {

	private let captionLabel = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = UIColor(hexString: "#8A8A8A")
	}

	private let valueLabel = UILabel().then {
		$0.font = .bud.heavy(size: 18)
		$0.textColor = UIColor(hexString: "#212121")
	}

	var body: Layout {
		VStack(alignment: .leading, spacing: 6) {
			captionLabel
			valueLabel
		}
	}

	func configure(label: String, value: String) {
		captionLabel.text = label
		valueLabel.text = value
		setNeedsLayout()
	}
}
