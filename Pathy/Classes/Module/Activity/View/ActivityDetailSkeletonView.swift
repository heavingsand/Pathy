//
//  ActivityDetailSkeletonView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import SnapKit
import UIKit

/// 活动详情面板骨架屏（设计稿 1856-314）：header / 两张图表卡片的灰块占位，
/// 所有灰块带同相位 shimmer 扫光；数据到达后由控制器渐隐移除
final class ActivityDetailSkeletonView: UIView {

	// MARK: - Properties

	private let titleBar = ShimmerBlockView()
	private let timeBar = ShimmerBlockView()
	private let statGroups = (0..<4).map { _ in SkeletonStatGroupView() }
	private let speedCard = SkeletonChartCardView(bottom: .distribution)
	private let elevationCard = SkeletonChartCardView(bottom: .statRows(1))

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
		addSubview(timeBar)
		statGroups.forEach(addSubview)
		addSubview(speedCard)
		addSubview(elevationCard)

		titleBar.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(35)
			make.leading.equalToSuperview().offset(18)
			make.width.equalTo(86)
			make.height.equalTo(16)
		}
		timeBar.snp.makeConstraints { make in
			make.top.equalTo(titleBar.snp.bottom).offset(8)
			make.leading.equalToSuperview().offset(18)
			make.width.equalTo(110)
			make.height.equalTo(12)
		}
		// 2×2 数据区：两列中心与真实 header 一致（左右 50 内边距的两等分列）
		for (index, group) in statGroups.enumerated() {
			group.snp.makeConstraints { make in
				if index < 2 {
					make.top.equalTo(timeBar.snp.bottom).offset(15)
				} else {
					make.top.equalTo(statGroups[0].snp.bottom).offset(18)
				}
				make.centerX.equalToSuperview()
					.multipliedBy(index % 2 == 0 ? 0.633 : 1.367)
			}
		}
		speedCard.snp.makeConstraints { make in
			make.top.equalTo(statGroups[2].snp.bottom).offset(21)
			make.leading.trailing.equalToSuperview().inset(18)
			make.height.equalTo(419)
		}
		elevationCard.snp.makeConstraints { make in
			make.top.equalTo(speedCard.snp.bottom).offset(15)
			make.leading.trailing.equalToSuperview().inset(18)
			make.height.equalTo(393)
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

		// caption 撑起组宽（70），否则组宽歧义导致 centerX 定位整体偏移
		captionBar.snp.makeConstraints { make in
			make.top.leading.trailing.equalToSuperview()
			make.width.equalTo(70)
			make.height.equalTo(10)
		}
		// 与真实 header 的列内居中对齐一致
		valueBar.snp.makeConstraints { make in
			make.top.equalTo(captionBar.snp.bottom).offset(8)
			make.centerX.bottom.equalToSuperview()
			make.width.equalTo(60)
			make.height.equalTo(16)
		}
	}
}

// MARK: - SkeletonChartCardView

/// 图表卡片占位：白卡 + 标题条 + 图表大块 + 底部内容
/// （Elevation 为统计条网格，Speed 为速度分布占位）
private final class SkeletonChartCardView: UIView {

	enum BottomContent {
		case statRows(Int)
		case distribution
	}

	private let titleBar = ShimmerBlockView()
	private let chartBlock = ShimmerBlockView()
	private let bottom: BottomContent

	init(bottom: BottomContent) {
		self.bottom = bottom
		super.init(frame: .zero)
		commonInit()
	}

	required init?(coder: NSCoder) {
		bottom = .statRows(1)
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

		switch bottom {
		case .statRows(let rowCount):
			let statBars = (0..<rowCount).map { _ in
				[SkeletonChartStatView(), SkeletonChartStatView()]
			}
			statBars.flatMap { $0 }.forEach(addSubview)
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
		case .distribution:
			let distributionView = SkeletonDistributionView()
			addSubview(distributionView)
			distributionView.snp.makeConstraints { make in
				make.top.equalTo(chartBlock.snp.bottom).offset(16)
				make.leading.trailing.equalToSuperview().inset(18)
			}
		}
	}
}

// MARK: - SkeletonDistributionView

/// 速度分布占位：标题条 + 胶囊色条 + 2×2 图例（与 SpeedDistributionView 同构）
private final class SkeletonDistributionView: UIView {

	private let titleBar = ShimmerBlockView(cornerRadius: 2)
	private let barBlock = ShimmerBlockView(cornerRadius: 5)
	private let legendItems = (0..<4).map { _ in SkeletonLegendItemView() }

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		addSubview(titleBar)
		addSubview(barBlock)
		legendItems.forEach(addSubview)

		titleBar.snp.makeConstraints { make in
			make.top.leading.equalToSuperview()
			make.width.equalTo(105)
			make.height.equalTo(13)
		}
		barBlock.snp.makeConstraints { make in
			make.top.equalTo(titleBar.snp.bottom).offset(14)
			make.leading.trailing.equalToSuperview()
			make.height.equalTo(10)
		}
		for (index, item) in legendItems.enumerated() {
			item.snp.makeConstraints { make in
				if index < 2 {
					make.top.equalTo(barBlock.snp.bottom).offset(18)
				} else {
					make.top.equalTo(legendItems[0].snp.bottom).offset(12)
				}
				if index % 2 == 0 {
					make.leading.equalToSuperview()
				} else {
					make.trailing.equalToSuperview()
				}
				make.width.equalTo(131)
				make.height.equalTo(10)
			}
		}
		legendItems[2].snp.makeConstraints { make in
			make.bottom.equalToSuperview()
		}
	}
}

// MARK: - SkeletonLegendItemView

/// 图例单项占位：色点 + 档位文字条 + 右侧百分比条
private final class SkeletonLegendItemView: UIView {

	private let dotBlock = ShimmerBlockView(cornerRadius: 3.5)
	private let nameBar = ShimmerBlockView(cornerRadius: 2)
	private let percentBar = ShimmerBlockView(cornerRadius: 2)

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		addSubview(dotBlock)
		addSubview(nameBar)
		addSubview(percentBar)

		dotBlock.snp.makeConstraints { make in
			make.leading.centerY.equalToSuperview()
			make.width.height.equalTo(7)
		}
		nameBar.snp.makeConstraints { make in
			make.leading.equalTo(dotBlock.snp.trailing).offset(7)
			make.centerY.equalToSuperview()
			make.width.equalTo(60)
			make.height.equalTo(10)
		}
		percentBar.snp.makeConstraints { make in
			make.trailing.centerY.equalToSuperview()
			make.width.equalTo(20)
			make.height.equalTo(10)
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

// ShimmerBlockView 已提为共享组件：Common/View/ShimmerBlockView.swift
