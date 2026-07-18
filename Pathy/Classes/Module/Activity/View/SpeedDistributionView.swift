//
//  SpeedDistributionView.swift
//  Pathy
//
//  Created by liujie on 2026/7/18.
//

import QuickLayout
import UIKit

/// 速度分布模块（设计稿 2648-15188）：标题 + 水平堆叠色条 + 2×2 图例。
/// 档位颜色按 items 顺序取固定色板；percent 为 0 的档不占色条长度、图例仍展示
@QuickLayout
final class SpeedDistributionView: UIView {

	/// 单个档位（label 带单位，percent 0...100，合计应为 100）
	struct Item {
		let label: String
		let percent: Int
	}

	// MARK: - Properties

	/// 档位色板：<低速 / 中低 / 中高 / 高速>（设计稿标注）
	private static let bucketColors: [UIColor] = [
		UIColor(hexString: "#F94949"),
		UIColor(hexString: "#FFC30D"),
		UIColor(hexString: "#1CD000"),
		UIColor(hexString: "#49BBF9"),
	]

	private let titleLabel = UILabel().then {
		$0.text = "Speed distribution"
		$0.font = .bud.heavy(size: 12)
		$0.textColor = .black
	}

	private let barView = StackedBarView()

	private var legendRows: [[LegendItemView]] = []

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			titleLabel
			barView
				.resizable()
				.frame(height: 10)
				.padding(.top, 14)
			VStack(spacing: 12) {
				for row in legendRows {
					HStack(spacing: 38) {
						for item in row {
							item.frame(maxWidth: .infinity)
						}
					}
				}
			}
			.padding(.top, 18)
		}
	}

	// MARK: - Public

	func configure(items: [Item]) {
		barView.segments = items.enumerated().map { index, item in
			(Self.bucketColors[index % Self.bucketColors.count], item.percent)
		}
		let legendItems = items.enumerated().map { index, item in
			LegendItemView().then {
				$0.configure(
					color: Self.bucketColors[index % Self.bucketColors.count],
					label: item.label,
					percent: item.percent
				)
			}
		}
		legendRows = stride(from: 0, to: legendItems.count, by: 2).map {
			Array(legendItems[$0..<min($0 + 2, legendItems.count)])
		}
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}
}

// MARK: - StackedBarView

/// 水平堆叠色条：胶囊裁切，底色打底后按 percent 自左向右填充各段
private final class StackedBarView: UIView {

	var segments: [(color: UIColor, percent: Int)] = [] {
		didSet { setNeedsDisplay() }
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .clear
		isOpaque = false
		contentMode = .redraw
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		backgroundColor = .clear
		isOpaque = false
		contentMode = .redraw
	}

	override func draw(_ rect: CGRect) {
		let clipPath = UIBezierPath(
			roundedRect: bounds, cornerRadius: bounds.height / 2
		)
		clipPath.addClip()
		UIColor(hexString: "#D9D9D9").setFill()
		clipPath.fill()

		var x = bounds.minX
		for segment in segments where segment.percent > 0 {
			let width = bounds.width * CGFloat(segment.percent) / 100
			segment.color.setFill()
			UIBezierPath(
				rect: CGRect(x: x, y: bounds.minY, width: width, height: bounds.height)
			).fill()
			x += width
		}
	}
}

// MARK: - LegendItemView

/// 图例单项：色点 + 档位文字 + 百分比（靠列右缘）
@QuickLayout
private final class LegendItemView: UIView {

	private let dotView = UIView().then {
		$0.layer.cornerRadius = 3.5
		$0.layer.masksToBounds = true
	}

	private let nameLabel = UILabel().then {
		$0.font = .bud.heavy(size: 10)
		$0.textColor = UIColor(hexString: "#676767")
	}

	private let percentLabel = UILabel().then {
		$0.font = .bud.medium(size: 10)
		$0.textColor = UIColor(hexString: "#A1A1A1")
		$0.textAlignment = .right
	}

	var body: Layout {
		HStack(alignment: .center, spacing: 0) {
			dotView.frame(width: 7, height: 7)
			nameLabel
				.padding(.leading, 7)
			Spacer()
			percentLabel
		}
	}

	func configure(color: UIColor, label: String, percent: Int) {
		dotView.backgroundColor = color
		nameLabel.text = label
		percentLabel.text = "\(percent)%"
		setNeedsLayout()
	}
}
