//
//  OnboardingPageIndicatorView.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import QuickLayout

/// 分页指示器：固定数量圆点，深色为当前步骤（纯展示，不响应点击）
@QuickLayout
final class OnboardingPageIndicatorView: UIView {

	// MARK: - Properties

	var currentPage: Int = 0 {
		didSet {
			guard currentPage != oldValue else { return }
			refresh()
		}
	}

	private let numberOfPages: Int
	private let dotViews: [UIImageView]

	/// 圆点直径 7、间距 10
	private enum Metrics {
		static let dotSize: CGFloat = 7
		static let spacing: CGFloat = 10
	}

	private static let currentColor = UIColor.textPrimary
	private static let normalColor = UIColor(hexString: "E5E5EA")

	// MARK: - Lifecycle

	init(numberOfPages: Int) {
		self.numberOfPages = numberOfPages
		self.dotViews = (0..<numberOfPages).map { _ in
			UIImageView(image: Self.dotImage)
		}
		super.init(frame: .zero)
		isUserInteractionEnabled = false
		refresh()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(spacing: Metrics.spacing) {
			ForEach(dotViews) { dot in
				dot.resizable()
					.frame(width: Metrics.dotSize, height: Metrics.dotSize)
			}
		}
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Private

	private func refresh() {
		for (index, dot) in dotViews.enumerated() {
			dot.tintColor = index == currentPage ? Self.currentColor : Self.normalColor
		}
	}

	/// 7×7 模板圆点图，颜色由 tintColor 驱动
	private static let dotImage: UIImage = {
		let size = CGSize(width: Metrics.dotSize, height: Metrics.dotSize)
		return UIGraphicsImageRenderer(size: size).image { _ in
			UIColor.white.setFill()
			UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).fill()
		}.withRenderingMode(.alwaysTemplate)
	}()
}
