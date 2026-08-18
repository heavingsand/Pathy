//
//  PhotoAccessPopupView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import UIKit

/// 相册权限引导弹窗内容（居中卡片）：Later / Go to Settings
@QuickLayout
final class PhotoAccessPopupView: UIView {

	// MARK: - Properties

	var onLater: (() -> Void)?
	var onGoToSettings: (() -> Void)?

	private let titleLabel = UILabel().then {
		$0.text = "Allow photo access"
		$0.font = .bud.heavy(size: 17)
		$0.textColor = UIColor(hexString: "#212121")
		$0.textAlignment = .center
	}

	private let messageLabel = UILabel().then {
		$0.text = "Pathloop needs access to your photos to save this image. You can turn it on in Settings."
		$0.font = .bud.roman(size: 13)
		$0.textColor = UIColor(hexString: "#43423F")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var laterButton = UIButton(type: .system).then {
		$0.setTitle("Later", for: .normal)
		$0.setTitleColor(.black, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.backgroundColor = UIColor(hexString: "#E5E5EA")
		$0.layer.cornerRadius = 12
		$0.layer.masksToBounds = true
		$0.addTarget(self, action: #selector(handleLater), for: .touchUpInside)
	}

	/// Go to Settings 渐变底（项目标准紫色渐变）
	private let settingsGradientView = GradientView(
		colors: [UIColor(hexString: "778EFE"), UIColor(hexString: "6665F1")],
		direction: .horizontal
	).then {
		$0.layer.cornerRadius = 12
		$0.layer.masksToBounds = true
		$0.isUserInteractionEnabled = false
	}

	private lazy var settingsButton = UIButton(type: .system).then {
		$0.setTitle("Go to Settings", for: .normal)
		$0.setTitleColor(.white, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.addTarget(self, action: #selector(handleGoToSettings), for: .touchUpInside)
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	/// 自定义说明文案（默认沿用保存图片场景）
	convenience init(message: String) {
		self.init(frame: .zero)
		messageLabel.text = message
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
			Spacer(8)
			messageLabel.resizable(axis: .horizontal)
			Spacer(16)
			HStack(spacing: 10) {
				laterButton.resizable().frame(width: 126, height: 44)
				ZStack {
					settingsGradientView.resizable().frame(width: 126, height: 44)
					settingsButton.resizable().frame(width: 126, height: 44)
				}
			}
		}
		.padding(.horizontal, 14)
		.padding(.vertical, 16)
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

	@objc private func handleLater() {
		onLater?()
	}

	@objc private func handleGoToSettings() {
		onGoToSettings?()
	}
}
