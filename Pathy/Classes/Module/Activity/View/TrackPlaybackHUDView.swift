//
//  TrackPlaybackHUDView.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import QuickLayout
import UIKit

/// 轨迹回放页顶部数据 HUD：活动标题 + 瞬时速度 / 海拔 / 已行距离三列。
/// 数值随播放实时更新（本期占位），Show Stats 关闭时整个 HUD（含标题）隐藏。
@QuickLayout
final class TrackPlaybackHUDView: UIView {

	// MARK: - Properties

	/// 是否隐藏副数据（Speed/Elevation/Distance 三列）
	private var statsHidden = false {
		didSet {
			guard oldValue != statsHidden else { return }
			refresh()
		}
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 14)
		$0.textColor = .white
		$0.textAlignment = .center
	}

	private lazy var speedColumn = PlaybackStatColumn()
	private lazy var elevationColumn = PlaybackStatColumn()
	private lazy var distanceColumn = PlaybackStatColumn()

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 24) {
			// 隐藏时标题与三列一并不显示（整个 HUD 收起）
			if !statsHidden {
				titleLabel
				HStack(alignment: .top, spacing: 12) {
					speedColumn.resizable(axis: .horizontal).frame(maxWidth: .infinity)
					elevationColumn.resizable(axis: .horizontal).frame(maxWidth: .infinity)
					distanceColumn.resizable(axis: .horizontal).frame(maxWidth: .infinity)
				}
				.frame(maxWidth: .infinity)
			}
		}
		.frame(maxWidth: .infinity)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: CGFloat.greatestFiniteMagnitude,
			height: CGFloat.greatestFiniteMagnitude
		))
	}

	// MARK: - Configure

	/// 配置标题与单位（数值由 `updateStats` 驱动；本期数值占位）
	func configure(
		title: String,
		speedUnit: String,
		elevationUnit: String,
		distanceUnit: String
	) {
		titleLabel.text = title
		speedColumn.configure(title: "Speed", value: "0.0", unit: speedUnit)
		elevationColumn.configure(title: "Elevation", value: "0", unit: elevationUnit)
		distanceColumn.configure(title: "Distance", value: "0.0", unit: distanceUnit)
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}

	/// 播放中实时更新三列数值（已格式化字符串）。仅改文本、不触发重排，适合逐帧调用
	func updateValues(speed: String, elevation: String, distance: String) {
		speedColumn.setValue(speed)
		elevationColumn.setValue(elevation)
		distanceColumn.setValue(distance)
	}

	/// 显隐整个 HUD（标题 + 三列）
	func setStatsHidden(_ hidden: Bool) {
		statsHidden = hidden
	}

	private func refresh() {
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}
}

// MARK: - PlaybackStatColumn

/// HUD 单列：小标签 + 数值 + 单位（白字，居中）
@QuickLayout
private final class PlaybackStatColumn: UIView {

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.medium(size: 10)
		$0.textColor = UIColor.white.withAlphaComponent(0.8)
		$0.textAlignment = .center
	}

	private lazy var valueLabel = UILabel().then {
		$0.font = .bud.heavy(size: 28)
		$0.textColor = .white
		$0.textAlignment = .center
		$0.adjustsFontSizeToFitWidth = true
		$0.minimumScaleFactor = 0.6
	}

	private lazy var unitLabel = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = UIColor.white.withAlphaComponent(0.8)
		$0.textAlignment = .center
	}

	var body: Layout {
		VStack(spacing: 4) {
			titleLabel
				.fixedSize(axis: .vertical)
			valueLabel
				.fixedSize(axis: .vertical)
			unitLabel
				.fixedSize(axis: .vertical)
		}
	}

	func configure(title: String, value: String, unit: String) {
		titleLabel.text = title
		valueLabel.text = value
		unitLabel.text = unit
		setNeedsLayout()
	}

	/// 仅更新数值文本（列宽等分固定，无需重排）
	func setValue(_ value: String) {
		valueLabel.text = value
	}
}
