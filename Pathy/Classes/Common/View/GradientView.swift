//
//  GradientView.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit

/// 通用渐变背景视图
///
/// 通过重写 `layerClass` 让根层直接使用 `CAGradientLayer`，
/// 渐变随视图尺寸自动布局，无需手动更新 frame。
///
/// ```swift
/// let gradientView = GradientView(
///     colors: [UIColor(hexString: "#778EFE"), UIColor(hexString: "#6665F1")],
///     direction: .diagonal
/// )
/// ```
class GradientView: UIView {

	// MARK: - Direction

	/// 渐变方向
	enum Direction {
		/// 左 → 右
		case horizontal
		/// 上 → 下
		case vertical
		/// 左上 → 右下
		case diagonal
		/// 自定义起止点（单位坐标系 0...1）
		case custom(start: CGPoint, end: CGPoint)

		fileprivate var points: (start: CGPoint, end: CGPoint) {
			switch self {
			case .horizontal:
				return (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
			case .vertical:
				return (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1))
			case .diagonal:
				return (CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1))
			case .custom(let start, let end):
				return (start, end)
			}
		}
	}

	// MARK: - Properties

	/// 渐变颜色（纯色背景传入两个相同颜色）
	var colors: [UIColor] = [] {
		didSet { applyColors() }
	}

	/// 渐变色标位置（0...1），nil 表示均匀分布
	var locations: [CGFloat]? {
		didSet { applyLocations() }
	}

	/// 渐变方向，默认上 → 下
	var direction: Direction = .vertical {
		didSet { applyDirection() }
	}

	override class var layerClass: AnyClass {
		CAGradientLayer.self
	}

	/// layerClass 已重写为 CAGradientLayer，强转必定成功
	private var gradientLayer: CAGradientLayer {
		layer as! CAGradientLayer
	}

	// MARK: - Lifecycle

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	convenience init(colors: [UIColor],
	                 direction: Direction = .vertical,
	                 locations: [CGFloat]? = nil) {
		self.init(frame: .zero)
		self.colors = colors
		self.direction = direction
		self.locations = locations
		// 构造器内的赋值不会触发属性观察器，需手动应用到渐变层
		applyColors()
		applyDirection()
		applyLocations()
	}

	override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
		super.traitCollectionDidChange(previousTraitCollection)
		// 动态色的 cgColor 不会随外观自动更新，需重新解析
		if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
			applyColors()
		}
	}

	// MARK: - Private

	private func commonInit() {
		applyDirection()
	}

	private func applyColors() {
		gradientLayer.colors = colors.isEmpty
			? nil
			: colors.map { $0.resolvedColor(with: traitCollection).cgColor }
	}

	private func applyDirection() {
		let points = direction.points
		gradientLayer.startPoint = points.start
		gradientLayer.endPoint = points.end
	}

	private func applyLocations() {
		gradientLayer.locations = locations?.map { NSNumber(value: $0) }
	}
}
