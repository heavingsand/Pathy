//
//  OnboardingVehicleCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import QuickLayout

/// 车辆类型选择卡片（150×200）：居中车辆图 + 底部名称，选中时紫色描边、浅紫底、右上角勾选角标
@QuickLayout
final class OnboardingVehicleCardView: UIView {

	// MARK: - Properties

	var isSelected: Bool = false {
		didSet {
			guard isSelected != oldValue else { return }
			setNeedsLayout()
			// 未上屏时（初始配置）直接应用，不做动画
			guard window != nil else {
				refresh()
				return
			}
			// 颜色/边框/角标整体交叉淡入淡出（borderColor 等 layer 属性不吃 UIView.animate）
			UIView.transition(
				with: self,
				duration: 0.25,
				options: [.transitionCrossDissolve, .allowUserInteraction]
			) {
				self.refresh()
				self.layoutIfNeeded()
			}
			guard isSelected else { return }
			// 选中卡片轻微缩放回弹
			transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
			UIView.animate(
				withDuration: 0.35,
				delay: 0,
				usingSpringWithDamping: 0.6,
				initialSpringVelocity: 0.5,
				options: [.allowUserInteraction]
			) {
				self.transform = .identity
			}
		}
	}

	var onTap: (() -> Void)?

	private let imageSize: CGSize
	private let imageTopInset: CGFloat

	private enum Metrics {
		static let cornerRadius: CGFloat = 16
		static let borderWidth: CGFloat = 1.5
		static let badgeSize: CGFloat = 24
		static let badgeInset: CGFloat = 4
		static let titleBottomInset: CGFloat = 22
	}

	private static let normalTintColor = UIColor(hexString: "8F96F0")
	private static let normalBorderColor = UIColor(hexString: "ECECF6")
	private static let selectedBackgroundColor = UIColor(hexString: "F0F1FE")

	// MARK: - Subviews

	private let imageView: UIImageView

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.medium(size: 16)
		$0.textAlignment = .center
	}

	/// 右上角勾选角标：紫底白勾
	private lazy var badgeView = UIImageView().then {
		$0.image = .onboardingVehicleSelected
		$0.contentMode = .scaleAspectFit
	}

	// MARK: - Lifecycle

	/// - Parameters:
	///   - imageSize: 车辆图显示尺寸（car 100×100 / motorbike 110×70）
	///   - imageTopInset: 车辆图距卡片顶部距离
	init(title: String, image: UIImage, imageSize: CGSize, imageTopInset: CGFloat) {
		self.imageSize = imageSize
		self.imageTopInset = imageTopInset
		self.imageView = UIImageView(image: image.withRenderingMode(.alwaysTemplate)).then {
			$0.contentMode = .scaleAspectFit
		}
		super.init(frame: .zero)
		titleLabel.text = title
		commonInit()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	private func commonInit() {
		layer.cornerRadius = Metrics.cornerRadius
		layer.cornerCurve = .continuous
		layer.borderWidth = Metrics.borderWidth
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
		refresh()
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			imageView.resizable()
				.frame(width: imageSize.width, height: imageSize.height)
				.padding(.top, imageTopInset)
			Spacer()
			titleLabel.padding(.bottom, Metrics.titleBottomInset)
		}
		.frame(maxWidth: .infinity)
		.overlay(alignment: .topTrailing) {
			if isSelected {
				badgeView.resizable()
					.frame(width: Metrics.badgeSize, height: Metrics.badgeSize)
					.padding(Metrics.badgeInset)
			}
		}
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}

	// MARK: - Private

	private func refresh() {
		if isSelected {
			backgroundColor = Self.selectedBackgroundColor
			layer.borderColor = tintColor.cgColor
			imageView.tintColor = tintColor
			titleLabel.textColor = tintColor
		} else {
			backgroundColor = .white
			layer.borderColor = Self.normalBorderColor.cgColor
			imageView.tintColor = Self.normalTintColor
			titleLabel.textColor = UIColor(hexString: "6E6E73")
		}
	}
}
