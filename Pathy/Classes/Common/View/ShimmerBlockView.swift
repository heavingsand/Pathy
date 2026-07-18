//
//  ShimmerBlockView.swift
//  Pathy
//
//  Created by liujie on 2026/7/14.
//

import UIKit

/// 骨架灰块：底色 #EDEDED + 从左到右循环扫过的高光带
final class ShimmerBlockView: UIView {

	private static let animationKey = "skeleton-shimmer"
	private static let baseColor = UIColor(hexString: "#EDEDED")
	private static let highlightColor = UIColor(hexString: "#F6F6F6")

	private let gradientLayer = CAGradientLayer()
	private let cornerRadius: CGFloat

	init(cornerRadius: CGFloat = 4) {
		self.cornerRadius = cornerRadius
		super.init(frame: .zero)
		commonInit()
	}

	required init?(coder: NSCoder) {
		cornerRadius = 4
		super.init(coder: coder)
		commonInit()
	}

	deinit {
		NotificationCenter.default.removeObserver(self)
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		gradientLayer.frame = bounds
	}

	override func didMoveToWindow() {
		super.didMoveToWindow()
		if window != nil {
			startShimmering()
		} else {
			gradientLayer.removeAnimation(forKey: Self.animationKey)
		}
	}

	// MARK: - Private

	private func commonInit() {
		layer.cornerRadius = cornerRadius
		layer.masksToBounds = true

		gradientLayer.colors = [
			Self.baseColor.cgColor,
			Self.highlightColor.cgColor,
			Self.baseColor.cgColor,
		]
		gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
		gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
		gradientLayer.locations = [-1, -0.5, 0]
		layer.addSublayer(gradientLayer)

		NotificationCenter.default.addObserver(
			self,
			selector: #selector(startShimmering),
			name: UIApplication.willEnterForegroundNotification,
			object: nil
		)
	}

	/// 启动扫光（重复调用安全：先移除旧动画）；beginTime 取整对齐让所有块同相位
	@objc private func startShimmering() {
		gradientLayer.removeAnimation(forKey: Self.animationKey)

		let animation = CABasicAnimation(keyPath: "locations")
		animation.fromValue = [-1, -0.5, 0]
		animation.toValue = [1, 1.5, 2]
		animation.duration = 1.2
		animation.repeatCount = .infinity
		animation.beginTime = gradientLayer.convertTime(CACurrentMediaTime(), from: nil)
			.rounded(.down)
		gradientLayer.add(animation, forKey: Self.animationKey)
	}
}
