//
//  TrendsDateRangeSelectorView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import Then
import UIKit

// MARK: - TrendsDateRangeSelectorView

/// 日期范围选择器：左右切换箭头 + 中间可点击的范围标题（带下拉图标）
@QuickLayout
final class TrendsDateRangeSelectorView: UIView {

	// MARK: - Public

	/// 切到上一个范围
	var onPrev: (() -> Void)?

	/// 切到下一个范围
	var onNext: (() -> Void)?

	/// 点击中间标题（弹出范围 picker）
	var onTitleTap: (() -> Void)?

	// MARK: - Subviews

	private lazy var prevButton = FixedSizeButton().then {
		$0.preferredSize = CGSize(width: 28, height: 28)
		$0.setImage(UIImage(named: "trends-date-prev"), for: .normal)
		$0.addTarget(self, action: #selector(handlePrev), for: .touchUpInside)
		Self.applyCircleStyle(to: $0)
	}

	private lazy var nextButton = FixedSizeButton().then {
		$0.preferredSize = CGSize(width: 28, height: 28)
		$0.setImage(UIImage(named: "trends-date-next"), for: .normal)
		$0.addTarget(self, action: #selector(handleNext), for: .touchUpInside)
		Self.applyCircleStyle(to: $0)
	}

	/// 白色圆形底 + 阴影（设计稿 501-6466，资源图只含箭头本身）
	private static func applyCircleStyle(to button: UIButton) {
		button.backgroundColor = .white
		button.layer.cornerRadius = 14
		button.layer.shadowColor = UIColor.black.cgColor
		button.layer.shadowOpacity = 0.05
		button.layer.shadowOffset = .zero
		button.layer.shadowRadius = 2
	}

	private let titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 16)
		$0.textColor = UIColor(hexString: "#6665F1")
		$0.textAlignment = .center
	}

	private let downIconView = UIImageView(
		image: UIImage(named: "trends-date-picker-down")
	)

	/// 标题 + 下拉图标的可点击容器
	private lazy var titleContainer = UIView().then {
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTitleTap))
		$0.addGestureRecognizer(tap)
	}

	// MARK: - Layout

	var body: Layout {
		ZStack {
			titleContainer
				.overlay {
					HStack(spacing: 12) {
						titleLabel.fixedSize()
						downIconView.fixedSize()
					}
				}
				.frame(maxWidth: .infinity, maxHeight: .infinity)
			HStack {
				prevButton.fixedSize()
				Spacer()
				nextButton.fixedSize()
			}
		}
		.padding(.vertical, 10)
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
		backgroundColor = .clear
	}

	// MARK: - Sizing

	override var intrinsicContentSize: CGSize {
		sizeThatFits(
			CGSize(
				width: CGFloat.greatestFiniteMagnitude,
				height: .greatestFiniteMagnitude
			)
		)
	}

	// MARK: - Public Methods

	/// 更新标题与两侧箭头可用状态
	func configure(title: String, canGoPrev: Bool, canGoNext: Bool) {
		titleLabel.text = title
		prevButton.isEnabled = canGoPrev
		prevButton.alpha = canGoPrev ? 1 : 0.3
		nextButton.isEnabled = canGoNext
		nextButton.alpha = canGoNext ? 1 : 0.3
		setNeedsLayout()
	}

	// MARK: - Actions

	@objc private func handlePrev() {
		onPrev?()
	}

	@objc private func handleNext() {
		onNext?()
	}

	@objc private func handleTitleTap() {
		onTitleTap?()
	}
}
