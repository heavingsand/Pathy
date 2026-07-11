//
//  LoadingIndicatorView.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import UIKit

/// 8-bar 放射状菊花加载指示器（Figma node 106:1773）
///
/// 8 根胶囊 bar 沿 45° 间隔放射排布，颜色为一圈由浅到深的灰阶；
/// 动画让色值序列在 bar 之间轮转，产生"深色高亮顺时针绕圈"的旋转错觉。
final class LoadingIndicatorView: UIView {

    // MARK: - Properties

    /// 8 个灰阶色，下标即 bar 位置（0 为正上方，顺时针递增；正上方最浅，左上最深）
    private static let barColors: [UIColor] = [
        UIColor(hexString: "#F3F3F3"),
        UIColor(hexString: "#E7E7E7"),
        UIColor(hexString: "#E2E2E2"),
        UIColor(hexString: "#D3D3D3"),
        UIColor(hexString: "#CECECE"),
        UIColor(hexString: "#C7C6C6"),
        UIColor(hexString: "#B4B4B4"),
        UIColor(hexString: "#9D9D9D"),
    ]

    /// 设计稿画布边长
    private static let designSize: CGFloat = 37
    /// 设计稿单根 bar 尺寸（宽 × 长）
    private static let barSize = CGSize(width: 3.7, height: 9.25)
    /// 色值轮转一整圈的时长
    private static let animationDuration: CFTimeInterval = 1.2
    private static let animationKey = "barColorCycle"

    private var barLayers: [CALayer] = []

    /// 是否处于动画中（离屏再回到窗口时据此恢复动画）
    private(set) var isAnimating = false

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
        backgroundColor = .clear
        isUserInteractionEnabled = false
        for color in Self.barColors {
            let bar = CALayer()
            bar.backgroundColor = color.cgColor
            bar.allowsEdgeAntialiasing = true
            layer.addSublayer(bar)
            barLayers.append(bar)
        }
    }

    // MARK: - Layout

    override var intrinsicContentSize: CGSize {
        CGSize(width: Self.designSize, height: Self.designSize)
    }

		override func sizeThatFits(_ size: CGSize) -> CGSize {
			CGSize(width: Self.designSize, height: Self.designSize)
		}

	override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }

        let scale = side / Self.designSize
        let barBounds = CGRect(
            origin: .zero,
            size: CGSize(width: Self.barSize.width * scale, height: Self.barSize.height * scale)
        )
        let center = CGPoint(x: bounds.midX, y: bounds.midY)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in barLayers.enumerated() {
            bar.bounds = barBounds
            bar.cornerRadius = barBounds.width / 2
            // 外半径(18.5) = 2 × bar 长(9.25)，anchorPoint.y = 2 使旋转轴恰为视图中心
            bar.anchorPoint = CGPoint(x: 0.5, y: 2.0)
            bar.position = center
            bar.transform = CATransform3DMakeRotation(CGFloat(index) * .pi / 4, 0, 0, 1)
        }
        CATransaction.commit()
    }

    // MARK: - Animation

    func startAnimating() {
        isAnimating = true
        addAnimations()
    }

    func stopAnimating() {
        isAnimating = false
        barLayers.forEach { $0.removeAnimation(forKey: Self.animationKey) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // 离屏后 Core Animation 会移除动画，回到窗口时（cell 复用/后台返回）恢复
        if window != nil, isAnimating {
            addAnimations()
        }
    }

    // MARK: - Private

    private func addAnimations() {
        let count = Self.barColors.count
        for (index, bar) in barLayers.enumerated() {
            bar.removeAnimation(forKey: Self.animationKey)

            // bar i 在第 t 步显示 colors[(i - t) % n]：最深色随 t 递增顺时针移动
            var values = (0..<count).map { Self.barColors[(index - $0 + count) % count].cgColor }
            values.append(values[0])

            // linear 让相邻色值间平滑过渡（discrete 跳变观感生硬）
            let animation = CAKeyframeAnimation(keyPath: "backgroundColor")
            animation.values = values
            animation.calculationMode = .linear
            animation.duration = Self.animationDuration
            animation.repeatCount = .infinity
            bar.add(animation, forKey: Self.animationKey)
        }
    }
}
