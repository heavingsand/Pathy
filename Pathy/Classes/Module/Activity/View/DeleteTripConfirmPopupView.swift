//
//  DeleteTripConfirmPopupView.swift
//  Pathy
//
//  Created by liujie on 2026/7/18.
//

import QuickLayout
import UIKit

/// 删除行程二次确认弹窗内容（居中卡片）：Cancel / Delete
@QuickLayout
final class DeleteTripConfirmPopupView: UIView {

	// MARK: - Properties

	var onCancel: (() -> Void)?
	var onDelete: (() -> Void)?

	private let titleLabel = UILabel().then {
		$0.text = "Delete This Trip?"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = UIColor(red: 0.29, green: 0.29, blue: 0.29, alpha: 1)
		$0.textAlignment = .center
	}

	private let messageLabel = UILabel().then {
		$0.text = "This trip and all of its data will be permanently deleted. This action can't be undone."
		$0.font = .bud.roman(size: 12)
		$0.textColor = UIColor(red: 0.39, green: 0.39, blue: 0.39, alpha: 1)
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var cancelButton = UIButton(type: .system).then {
		$0.setTitle("Cancel", for: .normal)
		$0.setTitleColor(.black, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.backgroundColor = UIColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 1)
		$0.layer.cornerRadius = 8
		$0.layer.masksToBounds = true
		$0.addTarget(self, action: #selector(handleCancel), for: .touchUpInside)
	}

	private lazy var deleteButton = UIButton(type: .system).then {
		$0.setTitle("Delete", for: .normal)
		$0.setTitleColor(.white, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.backgroundColor = UIColor(hexString: "#CC0505").withAlphaComponent(0.8)
		$0.layer.cornerRadius = 8
		$0.layer.masksToBounds = true
		$0.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)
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
				cancelButton.resizable().frame(width: 125, height: 36)
				deleteButton.resizable().frame(width: 125, height: 36)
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

	@objc private func handleCancel() {
		onCancel?()
	}

	@objc private func handleDelete() {
		onDelete?()
	}
}
