//
//  GenerateTripTopSpeedCardView.swift
//  Pathy
//
//  Created by liujie on 2026/8/3.
//

import QuickLayout
import UIKit

/// 生成行程页的最高速度卡片：标签（含单位）+ 行内输入框，整卡可点弹键盘
@QuickLayout
final class GenerateTripTopSpeedCardView: UIView {

	/// 输入变化回调：合法正数返回数值（用户单位），空/非法返回 nil
	var onValueChanged: ((Double?) -> Void)?

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.regular(size: 10)
		$0.textColor = UIColor(hexString: "#43423F")
	}

	private lazy var textField = UITextField().then {
		$0.font = .bud.regular(size: 15)
		$0.textColor = UIColor(hexString: "#1C1C1E")
		$0.attributedPlaceholder = NSAttributedString(
			string: "No limit",
			attributes: [.foregroundColor: UIColor(hexString: "#B3B3B3")]
		)
		$0.keyboardType = .decimalPad
		$0.addTarget(self, action: #selector(handleEditingChanged), for: .editingChanged)
	}

	private lazy var clearButton = UIButton(type: .system).then {
		$0.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
		$0.tintColor = UIColor(hexString: "#B3B3B3")
		// 图标随按钮尺寸缩放，视觉大小即按钮大小（10x10）
		$0.contentHorizontalAlignment = .fill
		$0.contentVerticalAlignment = .fill
		$0.isHidden = true
		$0.addTarget(self, action: #selector(handleClear), for: .touchUpInside)
	}

	// MARK: - Initialization

	/// - Parameter unitText: 速度单位文案（"km/h" / "mph"），拼进标题
	init(unitText: String) {
		super.init(frame: .zero)
		titleLabel.text = "Top Speed (optional)  |  \(unitText)"
		backgroundColor = .white
		layer.cornerRadius = 14
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.2
		layer.shadowOffset = .zero
		layer.shadowRadius = 1.2
		layer.masksToBounds = false
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		tap.delegate = self
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(alignment: .leading, spacing: 2) {
			titleLabel.fixedSize(axis: .vertical)
			// clearButton 与输入框同行，垂直居中对齐输入框
			HStack(alignment: .center, spacing: 12) {
				textField.fixedSize(axis: .vertical)
				Spacer()
				clearButton.resizable().frame(width: 14, height: 14)
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 14)
		.frame(maxWidth: .infinity)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Private

	/// 解析当前输入：正有限数才算有效（decimalPad 部分地区用逗号做小数点，统一替换）
	private var parsedValue: Double? {
		let text = (textField.text ?? "").replacingOccurrences(of: ",", with: ".")
		guard let value = Double(text), value.isFinite, value > 0 else { return nil }
		return value
	}

	private func notifyValueChanged() {
		clearButton.isHidden = (textField.text ?? "").isEmpty
		onValueChanged?(parsedValue)
	}

	// MARK: - Actions

	@objc private func handleTap() {
		textField.becomeFirstResponder()
	}

	@objc private func handleEditingChanged() {
		notifyValueChanged()
	}

	@objc private func handleClear() {
		textField.text = nil
		notifyValueChanged()
	}
}

// MARK: - UIGestureRecognizerDelegate

extension GenerateTripTopSpeedCardView: UIGestureRecognizerDelegate {

	/// 整卡 tap 不吃清除按钮的点击（触点可能落在按钮内部的 imageView 上）
	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldReceive touch: UITouch
	) -> Bool {
		guard let view = touch.view else { return true }
		return !view.isDescendant(of: clearButton)
	}
}
