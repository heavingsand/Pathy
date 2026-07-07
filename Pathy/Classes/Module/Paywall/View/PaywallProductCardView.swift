//
//  PaywallProductCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit
import QuickLayout

/// 付费墙商品卡片：名称 + 价格 + 选中指示，试用档位顶部悬出 "3 DAYS FREE" 徽标。
/// 容器总高 92 = 10pt 徽标悬出区 + 82pt 卡片，两张卡片共用容器高度保证行对齐。
@QuickLayout
final class PaywallProductCardView: UIView {

	// MARK: - Properties

	var onTap: (() -> Void)?

	var isSelected = false {
		didSet { applySelectionStyle() }
	}

	private var showsBadge = false

	/// 选中-普通卡填充色（Figma 转换器丢失该填充值，对照设计稿截图校准）
	private static let selectedFillColor = UIColor(hexString: "#778EFE")
	private static let selectedBorderColor = UIColor(hexString: "#6A6FF4")
	private static let unselectedBorderColor = UIColor(hexString: "#E4E8F6")

	private lazy var cardView = UIView().then {
		$0.backgroundColor = .clear
		$0.layer.cornerRadius = 14
		$0.layer.cornerCurve = .continuous
		$0.layer.borderWidth = 2
		$0.layer.borderColor = Self.unselectedBorderColor.cgColor
	}

	private lazy var nameLabel = UILabel().then {
		$0.font = .bud.medium(size: 16)
		$0.textColor = .black
	}

	private lazy var priceLabel = UILabel().then {
		$0.font = .bud.medium(size: 16)
		$0.textColor = .black
	}

	private lazy var checkImageView = UIImageView().then {
		$0.image = UIImage(named: "paywall- product-unselected")
		$0.contentMode = .scaleAspectFit
	}

	private lazy var badgeView = UIView().then {
		$0.backgroundColor = Self.selectedBorderColor
		$0.layer.cornerRadius = 12
		$0.layer.cornerCurve = .continuous
	}

	private lazy var badgeLabel = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = .white
		$0.text = "3 DAYS FREE"
	}

	// MARK: - Lifecycle

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	var body: Layout {
		ZStack(alignment: .top) {
			VStack(spacing: 0) {
				Spacer(10)
				ZStack {
					cardView.resizable()
					HStack(spacing: 4) {
						VStack(alignment: .leading, spacing: 3) {
							nameLabel
								.fixedSize(axis: .vertical)
							priceLabel
								.fixedSize(axis: .vertical)
						}
						Spacer()
						checkImageView.resizable().frame(width: 26, height: 26)
					}
					.padding(.leading, 10)
					.padding(.trailing, 12)
				}
			}
			if showsBadge {
				ZStack {
					badgeView.resizable()
					badgeLabel
				}
				.frame(width: 105, height: 24)
			}
		}
	}

	override var intrinsicContentSize: CGSize {
		CGSize(width: UIView.noIntrinsicMetric, height: 92)
	}

	// MARK: - Public

	func configure(name: String, price: String, showsBadge: Bool) {
		nameLabel.text = name
		priceLabel.text = price
		self.showsBadge = showsBadge
		applySelectionStyle()
		setNeedsLayout()
	}

	// MARK: - Private

	private func commonInit() {
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	@objc private func handleTap() {
		onTap?()
	}

	private func applySelectionStyle() {
		if isSelected {
			cardView.layer.borderColor = Self.selectedBorderColor.cgColor
			// 试用卡选中为白底描边，普通卡选中为浅紫填充
		} else {
			cardView.layer.borderColor = Self.unselectedBorderColor.cgColor
		}
		checkImageView.image = UIImage(
			named: isSelected ? "paywall- product-selected" : "paywall- product-unselected"
		)
	}
}
