//
//  CancelVideoPopupView.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import QuickLayout
import UIKit

/// 取消生成视频二次确认弹窗内容（居中卡片）：Keep generating / Cancel video
@QuickLayout
final class CancelVideoPopupView: UIView {

	// MARK: - Properties

	/// 继续生成（关闭弹窗）
	var onKeep: (() -> Void)?
	/// 确认取消
	var onConfirm: (() -> Void)?

	private let titleLabel = UILabel().then {
		$0.text = "Cancel this video?"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = UIColor(hexString: "#646464")
		$0.textAlignment = .center
	}

	private let messageLabel = UILabel().then {
		$0.text = "Your progress will be lost and can't be recovered."
		$0.font = .bud.roman(size: 12)
		$0.textColor = UIColor(hexString: "#646464")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var keepButton = UIButton(type: .system).then {
		$0.setTitle("Keep generating", for: .normal)
		$0.setTitleColor(.black, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.backgroundColor = UIColor(hexString: "#E6E6E6")
		$0.layer.cornerRadius = 8
		$0.layer.masksToBounds = true
		$0.addTarget(self, action: #selector(handleKeep), for: .touchUpInside)
	}

	private lazy var confirmButton = UIButton(type: .system).then {
		$0.setTitle("Cancel video", for: .normal)
		$0.setTitleColor(.white, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.backgroundColor = UIColor(hexString: "#B60000")
		$0.layer.cornerRadius = 8
		$0.layer.masksToBounds = true
		$0.addTarget(self, action: #selector(handleConfirm), for: .touchUpInside)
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
		layer.cornerRadius = 16
		layer.masksToBounds = true
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			titleLabel
			Spacer(10)
			messageLabel.resizable(axis: .horizontal)
			Spacer(19)
			HStack(spacing: 10) {
				keepButton.resizable().frame(width: 125, height: 36)
				confirmButton.resizable().frame(width: 125, height: 36)
			}
		}
		.padding(.horizontal, 15)
		.padding(.top, 16)
		.padding(.bottom, 13)
	}

	/// 弹窗固定宽度（Popup 基建按容器宽度询量，这里锁定设计宽度）
	private static let popupWidth: CGFloat = 290

	override var intrinsicContentSize: CGSize {
		systemLayoutSizeFitting(
			CGSize(width: Self.popupWidth, height: UIView.layoutFittingCompressedSize.height),
			withHorizontalFittingPriority: .required,
			verticalFittingPriority: .fittingSizeLevel
		)
	}

	override func systemLayoutSizeFitting(
		_ targetSize: CGSize,
		withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
		verticalFittingPriority: UILayoutPriority
	) -> CGSize {
		let size = sizeThatFits(
			CGSize(width: Self.popupWidth, height: .greatestFiniteMagnitude)
		)
		return CGSize(width: Self.popupWidth, height: size.height)
	}

	// MARK: - Actions

	@objc private func handleKeep() {
		onKeep?()
	}

	@objc private func handleConfirm() {
		onConfirm?()
	}
}
