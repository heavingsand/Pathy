//
//  ShareCardComponents.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import UIKit

// MARK: - ShareCardFooterView

/// 分享卡片通用 footer：logo + "Pathy" + 二维码
@QuickLayout
final class ShareCardFooterView: UIView {

	// MARK: - Properties

	private let logoView = UIImageView(image: UIImage(named: "app-logo")).then {
		$0.contentMode = .scaleAspectFit
	}

	private let nameLabel = UILabel().then {
		$0.text = "Pathy"
		$0.font = .bud.heavy(size: 14)
		$0.textColor = .white
	}

	private let qrCodeView = UIImageView(image: UIImage(named: "appstore-qrcode")).then {
		$0.contentMode = .scaleAspectFit
		$0.layer.cornerRadius = 4
		$0.layer.masksToBounds = true
	}

	var body: Layout {
		HStack(spacing: 10) {
			logoView.resizable().frame(width: 40, height: 40)
			nameLabel
			Spacer()
			qrCodeView.resizable().frame(width: 45, height: 45)
		}
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Public

	/// 深色内容变体（地图底等浅色背景上使用）
	func applyDarkContent() {
		nameLabel.textColor = UIColor(hexString: "#212121")
	}
}

// MARK: - ShareCardStatsView

/// 分享卡片统计组（Distance / Time 等），支持横向三列、纵向列表或 2×2 网格
@QuickLayout
final class ShareCardStatsView: UIView {

	struct Item {
		let caption: String
		let value: String
	}

	enum Axis {
		case horizontal
		case vertical
		/// 2×2 网格：两列各占半宽、内容居中（宽度需由外部显式撑满）
		case grid
	}

	// MARK: - Properties

	private let axis: Axis
	private let alignment: HorizontalAlignment
	/// grid 专用：行间距
	private let rowSpacing: CGFloat
	/// grid 专用：行间分隔线（nil 不显示）
	private let rowSeparatorView: UIView?
	private let captionLabels: [UILabel]
	private let valueLabels: [UILabel]

	// MARK: - Initialization

	init(
		items: [Item],
		axis: Axis,
		alignment: HorizontalAlignment = .leading,
		rowSpacing: CGFloat = 40,
		rowSeparatorColor: UIColor? = nil
	) {
		self.axis = axis
		self.alignment = alignment
		self.rowSpacing = rowSpacing
		rowSeparatorView = rowSeparatorColor.map { color in
			UIView().then { $0.backgroundColor = color }
		}
		captionLabels = items.map { item in
			UILabel().then {
				$0.text = item.caption
				$0.font = .bud.roman(size: 10)
				$0.textColor = UIColor.white.withAlphaComponent(0.8)
			}
		}
		valueLabels = items.map { item in
			UILabel().then {
				$0.text = item.value
				$0.font = .bud.black(size: 16)
				$0.textColor = .white
			}
		}
		super.init(frame: .zero)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	var body: Layout {
		switch axis {
		case .horizontal:
			HStack(alignment: .top, spacing: 25) {
				for (caption, value) in zip(captionLabels, valueLabels) {
					VStack(alignment: alignment, spacing: 1) {
						caption
						value
					}
				}
			}
		case .vertical:
			VStack(alignment: alignment, spacing: 8) {
				for (caption, value) in zip(captionLabels, valueLabels) {
					VStack(alignment: alignment, spacing: 1) {
						caption
							.fixedSize(axis: .vertical)
						value
							.fixedSize(axis: .vertical)
					}
				}
			}
		case .grid:
			VStack(spacing: 0) {
				gridRow(startIndex: 0)
				if let rowSeparatorView {
					// 分隔线贴近第二行上方（设计稿 divider 与下行间距 1）
					Spacer(rowSpacing - 2)
					rowSeparatorView.resizable(axis: .horizontal).frame(height: 1)
					Spacer(1)
				} else {
					Spacer(rowSpacing)
				}
				gridRow(startIndex: 2)
			}
		}
	}

	/// 网格行：两格各占半宽、内容居中（列中心落在 25% / 75% 宽度处）
	private func gridRow(startIndex: Int) -> Layout {
		HStack(alignment: .top, spacing: 0) {
			for index in startIndex..<min(startIndex + 2, captionLabels.count) {
				VStack(alignment: .center, spacing: 1) {
					captionLabels[index]
						.fixedSize(axis: .vertical)
					valueLabels[index]
						.fixedSize(axis: .vertical)
				}
				.frame(maxWidth: .infinity)
			}
		}
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Public

	/// 深色内容变体（地图底等浅色背景上使用）
	func applyDarkContent() {
		captionLabels.forEach { $0.textColor = UIColor(hexString: "#43423F") }
		valueLabels.forEach { $0.textColor = UIColor(hexString: "#212121") }
	}

	/// 更新数值（顺序与初始化 items 一致）
	func update(values: [String]) {
		for (label, value) in zip(valueLabels, values) {
			label.text = value
		}
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}
}
