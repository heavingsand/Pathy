//
//  BackgroundRefreshPopupView.swift
//  Pathy
//
//  Created by liujie on 2026/7/31.
//

import QuickLayout
import UIKit

/// 后台 App 刷新引导弹窗内容（居中卡片）：Not Now / Open Settings
@QuickLayout
final class BackgroundRefreshPopupView: UIView {

	// MARK: - Properties

	var onNotNow: (() -> Void)?
	var onOpenSettings: (() -> Void)?

	private let titleLabel = UILabel().then {
		$0.text = "Background App Refresh Needed"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = UIColor(hexString: "#212121")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private let messageLabel = UILabel().then {
		$0.text = "Turn on Background App Refresh so Pathloop can keep tracking your drive while running in the background."
		$0.font = .bud.medium(size: 12)
		$0.textColor = UIColor(hexString: "#43423F")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var notNowButton = UIButton(type: .system).then {
		$0.setTitle("Not Now", for: .normal)
		$0.setTitleColor(.black, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.backgroundColor = UIColor(hexString: "#E5E5EA")
		$0.layer.cornerRadius = 12
		$0.layer.masksToBounds = true
		$0.addTarget(self, action: #selector(handleNotNow), for: .touchUpInside)
	}

	/// Open Settings 渐变底（项目标准紫色渐变）
	private let settingsGradientView = GradientView(
		colors: [UIColor(hexString: "778EFE"), UIColor(hexString: "6665F1")],
		direction: .horizontal
	).then {
		$0.layer.cornerRadius = 12
		$0.layer.masksToBounds = true
		$0.isUserInteractionEnabled = false
	}

	private lazy var settingsButton = UIButton(type: .system).then {
		$0.setTitle("Open Settings", for: .normal)
		$0.setTitleColor(.white, for: .normal)
		$0.titleLabel?.font = .bud.regular(size: 14)
		$0.addTarget(self, action: #selector(handleOpenSettings), for: .touchUpInside)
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
			titleLabel.resizable(axis: .horizontal)
			Spacer(8)
			messageLabel.resizable(axis: .horizontal)
			Spacer(16)
			HStack(spacing: 10) {
				notNowButton.resizable().frame(width: 126, height: 44)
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

	@objc private func handleNotNow() {
		onNotNow?()
	}

	@objc private func handleOpenSettings() {
		onOpenSettings?()
	}
}
