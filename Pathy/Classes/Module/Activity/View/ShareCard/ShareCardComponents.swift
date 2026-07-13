//
//  ShareCardComponents.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import UIKit

// MARK: - ShareCardFooterView

/// 分享卡片通用 footer：分隔线 + logo + "Pathy" + 二维码
@QuickLayout
final class ShareCardFooterView: UIView {

	// MARK: - Properties

	private let separatorView = UIView().then {
		$0.backgroundColor = UIColor.white.withAlphaComponent(0.4)
	}

	// TODO: - 替换设计切图（logo 暂用灰色占位）
	private let logoView = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#B5B5B5")
		$0.layer.cornerRadius = 10
		$0.layer.masksToBounds = true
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
		VStack(spacing: 8) {
			separatorView.resizable(axis: .horizontal).frame(height: 1 / UIScreen.main.scale)
			HStack(spacing: 10) {
				logoView.resizable().frame(width: 40, height: 40)
				nameLabel
				Spacer()
				qrCodeView.resizable().frame(width: 45, height: 45)
			}
		}
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Public

	/// 深色内容变体（地图底等浅色背景上使用）
	func applyDarkContent() {
		separatorView.backgroundColor = UIColor(hexString: "#212121").withAlphaComponent(0.2)
		nameLabel.textColor = UIColor(hexString: "#212121")
	}
}

// MARK: - ShareCardStatsView

/// 分享卡片统计组（Distance / Time / Average Speed），支持横向三列或纵向列表
@QuickLayout
final class ShareCardStatsView: UIView {

	struct Item {
		let caption: String
		let value: String
	}

	enum Axis {
		case horizontal
		case vertical
	}

	// MARK: - Properties

	private let axis: Axis
	private let alignment: HorizontalAlignment
	private let captionLabels: [UILabel]
	private let valueLabels: [UILabel]

	// MARK: - Initialization

	init(items: [Item], axis: Axis, alignment: HorizontalAlignment = .leading) {
		self.axis = axis
		self.alignment = alignment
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
