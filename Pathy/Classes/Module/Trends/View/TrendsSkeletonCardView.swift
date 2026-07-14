//
//  TrendsSkeletonCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/14.
//

import SnapKit
import UIKit

// MARK: - TrendsPageSkeletonView

/// 趋势页单页加载骨架（设计稿 506-373/709/566、506-1566、506-1528）：
/// 三张骨架卡对应 Driving Status / Total Miles / Trip Overview，
/// 灰块带 shimmer 扫光；卡片间距与真实卡片一致（25/20）
final class TrendsPageSkeletonView: UIView {

	// MARK: - Initialization

	init(period: TrendsPeriod) {
		super.init(frame: .zero)
		isUserInteractionEnabled = false

		let statusCard = TrendsSkeletonStatusCardView(period: period)
		let totalCard = TrendsSkeletonTotalCardView()
		let overviewCard = TrendsSkeletonOverviewCardView()
		addSubview(statusCard)
		addSubview(totalCard)
		addSubview(overviewCard)

		statusCard.snp.makeConstraints { make in
			make.top.leading.trailing.equalToSuperview()
		}
		totalCard.snp.makeConstraints { make in
			make.top.equalTo(statusCard.snp.bottom).offset(25)
			make.leading.trailing.equalToSuperview()
		}
		overviewCard.snp.makeConstraints { make in
			make.top.equalTo(totalCard.snp.bottom).offset(20)
			make.leading.trailing.bottom.equalToSuperview()
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}

// MARK: - TrendsSkeletonCardBaseView

/// 骨架白卡基类：与真实卡片同款圆角阴影 + 左上标题条
private class TrendsSkeletonCardBaseView: UIView {

	let titleBar = ShimmerBlockView()

	init(titleSize: CGSize = CGSize(width: 80, height: 18)) {
		super.init(frame: .zero)
		backgroundColor = .white
		layer.cornerRadius = 8
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.05
		layer.shadowOffset = .zero
		layer.shadowRadius = 2

		addSubview(titleBar)
		titleBar.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(25)
			make.leading.equalToSuperview().offset(17)
			make.size.equalTo(titleSize)
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}

// MARK: - TrendsSkeletonStatusCardView

/// Driving Status 骨架：标题条 + 一整块灰色大块，尺寸随周期不同
/// （506-373 周 58 高 / 506-709 月 226 高 / 506-566 年 153 高）
private final class TrendsSkeletonStatusCardView: TrendsSkeletonCardBaseView {

	private let contentBlock = ShimmerBlockView()

	init(period: TrendsPeriod) {
		super.init()

		let blockTop: CGFloat
		let blockHeight: CGFloat
		let blockBottom: CGFloat
		switch period {
		case .week: (blockTop, blockHeight, blockBottom) = (66, 58, 25)
		case .month: (blockTop, blockHeight, blockBottom) = (66, 226, 25)
		case .year: (blockTop, blockHeight, blockBottom) = (73, 153, 42)
		}

		addSubview(contentBlock)
		contentBlock.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(blockTop)
			make.leading.trailing.equalToSuperview().inset(17)
			make.height.equalTo(blockHeight)
			make.bottom.equalToSuperview().inset(blockBottom)
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}

// MARK: - TrendsSkeletonTotalCardView

/// Total Miles 骨架（506-1566）：标题条 + 三列（标签条 + 值条）
private final class TrendsSkeletonTotalCardView: TrendsSkeletonCardBaseView {

	init() {
		super.init(titleSize: CGSize(width: 86, height: 16))

		// 三列 x 偏移与设计稿一致：17 / 102 / 201
		for offset in [17, 102, 201] {
			let captionBar = ShimmerBlockView(cornerRadius: 2)
			let valueBar = ShimmerBlockView(cornerRadius: 2)
			addSubview(captionBar)
			addSubview(valueBar)
			captionBar.snp.makeConstraints { make in
				make.top.equalToSuperview().offset(61)
				make.leading.equalToSuperview().offset(offset)
				make.width.equalTo(70)
				make.height.equalTo(12)
			}
			valueBar.snp.makeConstraints { make in
				make.top.equalTo(captionBar.snp.bottom).offset(6)
				make.leading.equalTo(captionBar)
				make.width.equalTo(60)
				make.height.equalTo(12)
				make.bottom.equalToSuperview().inset(25)
			}
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}

// MARK: - TrendsSkeletonOverviewCardView

/// Trip Overview 骨架（506-1528）：标题条 + 图表大灰块 + 图下两组（值条 + 标签条）
private final class TrendsSkeletonOverviewCardView: TrendsSkeletonCardBaseView {

	init() {
		super.init()

		let chartBlock = ShimmerBlockView()
		addSubview(chartBlock)
		chartBlock.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(63)
			make.leading.trailing.equalToSuperview().inset(38)
			make.height.equalTo(214)
		}

		// 两组统计条 x 偏移与设计稿一致：50 / 195
		for offset in [50, 195] {
			let valueBar = ShimmerBlockView(cornerRadius: 0)
			let captionBar = ShimmerBlockView(cornerRadius: 0)
			addSubview(valueBar)
			addSubview(captionBar)
			valueBar.snp.makeConstraints { make in
				make.top.equalTo(chartBlock.snp.bottom).offset(38)
				make.leading.equalToSuperview().offset(offset)
				make.width.equalTo(83)
				make.height.equalTo(20)
			}
			captionBar.snp.makeConstraints { make in
				make.top.equalTo(valueBar.snp.bottom).offset(4)
				make.leading.equalTo(valueBar)
				make.width.equalTo(92)
				make.height.equalTo(12)
				make.bottom.equalToSuperview().inset(25)
			}
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}
