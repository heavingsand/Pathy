//
//  GenerateTripRouteCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import QuickLayout
import UIKit

/// 生成行程页的路线卡片：起点行 + 分隔线 + 终点行
@QuickLayout
final class GenerateTripRouteCardView: UIView {

	var onStartTapped: (() -> Void)?
	var onEndTapped: (() -> Void)?

	/// 页面级左右边距（intrinsic 测量宽度用）
	private static let pageHorizontalMargin: CGFloat = 16

	private lazy var startRow = RouteLocationRowView(
		// TODO: - 圆点颜色从截图取近似系统色，待对稿确认
		dotColor: UIColor(hexString: "#34C759"),
		title: "Start Location",
		placeholder: "Search start location"
	).then {
		$0.onTap = { [weak self] in self?.onStartTapped?() }
	}

	private lazy var endRow = RouteLocationRowView(
		dotColor: UIColor(hexString: "#FF3B30"),
		title: "End Location",
		placeholder: "Search end location"
	).then {
		$0.onTap = { [weak self] in self?.onEndTapped?() }
	}

	private lazy var separator = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EEEEEE")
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
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			startRow
			separator
				.resizable()
				.frame(
					maxWidth: .infinity,
					minHeight: 1 / UIScreen.main.scale,
					maxHeight: 1 / UIScreen.main.scale
				)
			endRow
		}
		.frame(maxWidth: .infinity)
	}

	/// 地点名可能折行，按实际展示宽度（屏宽 - 页面边距）测量高度
	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: UIScreen.main.bounds.width - Self.pageHorizontalMargin * 2,
			height: CGFloat.greatestFiniteMagnitude
		))
	}

	// MARK: - Public

	func setStartLocation(_ name: String?) {
		startRow.setValue(name)
		invalidateIntrinsicContentSize()
	}

	func setEndLocation(_ name: String?) {
		endRow.setValue(name)
		invalidateIntrinsicContentSize()
	}
}

// MARK: - RouteLocationRowView

/// 路线卡片内的单行：圆点 + 标签/值 + 右箭头，整行可点
@QuickLayout
private final class RouteLocationRowView: UIView {

	var onTap: (() -> Void)?

	private let placeholder: String

	private lazy var dotView = UIView()

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.regular(size: 10)
		$0.textColor = UIColor(hexString: "#43423F")
	}

	private lazy var valueLabel = UILabel().then {
		$0.font = .bud.regular(size: 15)
		$0.numberOfLines = 0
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

	init(dotColor: UIColor, title: String, placeholder: String) {
		self.placeholder = placeholder
		super.init(frame: .zero)
		dotView.backgroundColor = dotColor
		dotView.layer.cornerRadius = 5
		titleLabel.text = title
		setValue(nil)
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(alignment: .center, spacing: 12) {
			dotView.resizable().frame(width: 10, height: 10)
			VStack(alignment: .leading, spacing: 2) {
				titleLabel.fixedSize(axis: .vertical)
				valueLabel
			}
			Spacer()
			chevronView.frame(width: 28, height: 28)
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	/// nil / 空串展示占位文案与占位色
	func setValue(_ text: String?) {
		if let text, !text.isEmpty {
			valueLabel.text = text
			valueLabel.textColor = UIColor(hexString: "#1C1C1E")
		} else {
			valueLabel.text = placeholder
			valueLabel.textColor = UIColor(hexString: "#B5B4B1")
		}
		setNeedsLayout()
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}
}
