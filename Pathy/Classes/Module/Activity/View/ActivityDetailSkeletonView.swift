//
//  ActivityDetailSkeletonView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import SnapKit
import UIKit

/// 活动详情面板骨架屏（设计稿 1856-314）：header / notes / 两张图表卡片的灰块占位，
/// 所有灰块带同相位 shimmer 扫光；数据到达后由控制器渐隐移除
final class ActivityDetailSkeletonView: UIView {

	// MARK: - Properties

	private let titleBar = ShimmerBlockView()
	private let statGroups = (0..<3).map { _ in SkeletonStatGroupView() }
	private let noteLines = (0..<3).map { _ in ShimmerBlockView() }
	private let elevationCard = SkeletonChartCardView(statRowCount: 1)
	private let speedCard = SkeletonChartCardView(statRowCount: 2)

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	// MARK: - Private

	private func commonInit() {
		// 透明底：露出面板底色与 grabber，数据到达前真实内容处于隐藏态
		backgroundColor = .clear
		isUserInteractionEnabled = false

		addSubview(titleBar)
		statGroups.forEach(addSubview)
		noteLines.forEach(addSubview)
		addSubview(elevationCard)
		addSubview(speedCard)

		titleBar.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(35)
			make.leading.equalToSuperview().offset(18)
			make.width.equalTo(86)
			make.height.equalTo(16)
		}
		for (index, group) in statGroups.enumerated() {
			group.snp.makeConstraints { make in
				make.top.equalTo(titleBar.snp.bottom).offset(10)
				make.leading.equalToSuperview().offset(18 + index * 92)
			}
		}
		for (index, line) in noteLines.enumerated() {
			line.snp.makeConstraints { make in
				make.top.equalToSuperview().offset(106 + index * 19)
				make.leading.trailing.equalToSuperview().inset(18)
				make.height.equalTo(14)
			}
		}
		elevationCard.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(193)
			make.leading.trailing.equalToSuperview().inset(18)
			make.height.equalTo(393)
		}
		speedCard.snp.makeConstraints { make in
			make.top.equalTo(elevationCard.snp.bottom).offset(15)
			make.leading.trailing.equalToSuperview().inset(18)
			make.height.equalTo(436)
			make.bottom.equalToSuperview()
		}
	}
}

// MARK: - SkeletonStatGroupView

/// 统计占位（设计稿 1539-13098）：上标签条 70×10 + 下数值条 60×16
private final class SkeletonStatGroupView: UIView {

	private let captionBar = ShimmerBlockView(cornerRadius: 2)
	private let valueBar = ShimmerBlockView(cornerRadius: 2)

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		addSubview(captionBar)
		addSubview(valueBar)

		captionBar.snp.makeConstraints { make in
			make.top.leading.equalToSuperview()
			make.width.equalTo(70)
			make.height.equalTo(10)
		}
		valueBar.snp.makeConstraints { make in
			make.top.equalTo(captionBar.snp.bottom).offset(4)
			make.leading.bottom.equalToSuperview()
			make.width.equalTo(60)
			make.height.equalTo(16)
		}
	}
}

// MARK: - SkeletonChartCardView

/// 图表卡片占位：白卡 + 标题条 + 图表大块 + 统计条网格
private final class SkeletonChartCardView: UIView {

	private let titleBar = ShimmerBlockView()
	private let chartBlock = ShimmerBlockView()
	private let statBars: [[SkeletonChartStatView]]

	init(statRowCount: Int) {
		statBars = (0..<statRowCount).map { _ in
			[SkeletonChartStatView(), SkeletonChartStatView()]
		}
		super.init(frame: .zero)
		commonInit()
	}

	required init?(coder: NSCoder) {
		statBars = [[SkeletonChartStatView(), SkeletonChartStatView()]]
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		// 与真实图表卡片同款白卡样式
		backgroundColor = .white
		layer.cornerRadius = 8
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.05
		layer.shadowOffset = .zero
		layer.shadowRadius = 2

		addSubview(titleBar)
		addSubview(chartBlock)
		statBars.flatMap { $0 }.forEach(addSubview)

		titleBar.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(25)
			make.leading.equalToSuperview().offset(17)
			make.width.equalTo(80)
			make.height.equalTo(18)
		}
		chartBlock.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(63)
			make.leading.trailing.equalToSuperview().inset(28)
			make.height.equalTo(228)
		}
		for (rowIndex, row) in statBars.enumerated() {
			for (columnIndex, bar) in row.enumerated() {
				bar.snp.makeConstraints { make in
					make.top.equalTo(chartBlock.snp.bottom).offset(28 + rowIndex * 56)
					make.leading.equalToSuperview().offset(50 + columnIndex * 145)
					make.width.equalTo(94)
					make.height.equalTo(36)
				}
			}
		}
	}
}

// MARK: - SkeletonChartStatView

/// 图表卡片统计占位（设计稿 1539-13039）：上数值条 83×20 + 下标签条 92×12，总框 94×36
private final class SkeletonChartStatView: UIView {

	private let valueBar = ShimmerBlockView(cornerRadius: 0)
	private let captionBar = ShimmerBlockView(cornerRadius: 0)

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		addSubview(valueBar)
		addSubview(captionBar)

		valueBar.snp.makeConstraints { make in
			make.top.leading.equalToSuperview()
			make.width.equalTo(83)
			make.height.equalTo(20)
		}
		captionBar.snp.makeConstraints { make in
			make.leading.bottom.equalToSuperview()
			make.width.equalTo(92)
			make.height.equalTo(12)
		}
	}
}

// MARK: - ShimmerBlockView

/// 骨架灰块：底色 #EDEDED + 从左到右循环扫过的高光带
private final class ShimmerBlockView: UIView {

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
