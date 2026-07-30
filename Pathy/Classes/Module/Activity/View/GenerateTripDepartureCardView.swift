//
//  GenerateTripDepartureCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import QuickLayout
import UIKit

/// 生成行程页的出发时间卡片：单行 标签/值 + 右箭头，整卡可点
@QuickLayout
final class GenerateTripDepartureCardView: UIView {

	var onTap: (() -> Void)?

	private lazy var titleLabel = UILabel().then {
		$0.text = "Departure Time (optional)"
		$0.font = .bud.regular(size: 10)
		$0.textColor = UIColor(hexString: "#43423F")
	}

	private lazy var valueLabel = UILabel().then {
		$0.font = .bud.regular(size: 15)
		$0.textColor = .black
	}

	private lazy var chevronView = UIImageView(
		image: UIImage(
			systemName: "chevron.right",
			withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
		)
	).then {
		$0.tintColor = .black
		$0.contentMode = .center
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .white
		layer.cornerRadius = 14
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.2
		layer.shadowOffset = .zero
		layer.shadowRadius = 1.2
		layer.masksToBounds = false
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(alignment: .center, spacing: 12) {
			VStack(alignment: .leading, spacing: 2) {
				titleLabel.fixedSize(axis: .vertical)
				valueLabel.fixedSize(axis: .vertical)
			}
			Spacer()
			chevronView.frame(width: 28, height: 28)
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 14)
		.frame(maxWidth: .infinity)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Public

	func setValue(_ text: String) {
		valueLabel.text = text
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}
}
