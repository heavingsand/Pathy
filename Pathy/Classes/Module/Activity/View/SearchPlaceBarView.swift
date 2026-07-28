//
//  SearchPlaceBarView.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import QuickLayout
import UIKit

/// 搜索位置页的输入框：搜索图标 + 文本输入
@QuickLayout
final class SearchPlaceBarView: UIView {

	var onTextChanged: ((String) -> Void)?

	/// 当前输入文本
	var text: String { textField.text ?? "" }

	private lazy var iconView = UIImageView(image: UIImage(named: "activity-search-place")).then {
		$0.contentMode = .scaleAspectFit
	}

	private lazy var textField = UITextField().then {
		$0.font = .bud.regular(size: 15)
		$0.textColor = UIColor(hexString: "#1C1C1E")
		$0.attributedPlaceholder = NSAttributedString(
			string: "Search location",
			attributes: [.foregroundColor: UIColor(hexString: "#B5B4B1")]
		)
		$0.returnKeyType = .search
		$0.autocorrectionType = .no
		$0.clearButtonMode = .whileEditing
		$0.addTarget(self, action: #selector(handleTextChanged), for: .editingChanged)
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = UIColor(hexString: "#F2F2F3")
		layer.cornerRadius = 10
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(alignment: .center, spacing: 8) {
			iconView.resizable().frame(width: 24, height: 24)
			textField.resizable(axis: .horizontal).frame(maxWidth: .infinity)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
		.frame(maxWidth: .infinity)
	}

	/// body 横向全弹性，只报高度（9 + 24 + 9），宽度由外部约束钉死
	override var intrinsicContentSize: CGSize {
		CGSize(width: UIView.noIntrinsicMetric, height: 42)
	}

	// MARK: - Public

	/// 弹出键盘并聚焦输入框
	func focus() {
		textField.becomeFirstResponder()
	}

	// MARK: - Actions

	@objc private func handleTextChanged() {
		onTextChanged?(text)
	}
}
