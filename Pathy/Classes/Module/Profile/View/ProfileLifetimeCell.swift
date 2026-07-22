//
//  ProfileLifetimeCell.swift
//  Pathy
//
//  Created by liujie on 2026/7/18.
//

import QuickLayout
import Then
import UIKit

// MARK: - LifetimeStats

/// 生涯累计统计（来自 GET /user/info）
nonisolated struct LifetimeStats: Sendable {
	/// 累计活动距离，米
	let distanceMeters: Double
	/// 累计活动时长，秒
	let timeSeconds: Double
	/// 累计活动次数
	let trips: Int
}

// MARK: - ProfileLifetimeCell

/// Lifetime 三宫格：总里程 / 总时长 / 总行程数
@QuickLayout
final class ProfileLifetimeCell: UICollectionViewCell {
	static var identifier: String {
		"ProfileLifetimeCell"
	}

	private lazy var distanceColumn = LifetimeStatColumnView()
	private lazy var timeColumn = LifetimeStatColumnView()
	private lazy var tripsColumn = LifetimeStatColumnView()

	private static let groupingFormatter = NumberFormatter().then {
		$0.numberStyle = .decimal
		$0.maximumFractionDigits = 0
	}

	var body: Layout {
		HStack(spacing: 4) {
			distanceColumn.frame(maxWidth: .infinity)
			timeColumn.frame(maxWidth: .infinity)
			tripsColumn.frame(maxWidth: .infinity)
		}
		.frame(height: 67)
	}

	func configure(stats: LifetimeStats?, useMiles: Bool) {
		let stats = stats ?? LifetimeStats(distanceMeters: 0, timeSeconds: 0, trips: 0)

		let distance = stats.distanceMeters / (useMiles ? 1609.34 : 1000)
		let distanceText = distance <= 0
			? "0"
			: Self.groupingFormatter.string(from: NSNumber(value: distance)) ?? "0"
		distanceColumn.configure(value: distanceText, label: useMiles ? "mi" : "km")

		timeColumn.configure(value: Self.formatTime(seconds: stats.timeSeconds), label: "time")
		tripsColumn.configure(value: "\(max(0, stats.trips))", label: "trips")
		setNeedsLayout()
	}

	/// ≥1h 显示整数小时（如 "42h"），<1h 显示整数分钟（如 "35m"），0 显示 "0"
	private static func formatTime(seconds: Double) -> String {
		guard seconds > 0 else { return "0" }
		let hours = Int(seconds / 3600)
		if hours >= 1 {
			return "\(hours)h"
		}
		return "\(max(1, Int(seconds / 60)))m"
	}
}

// MARK: - LifetimeStatColumnView

/// 单格统计：数值（上，紫色粗体）+ 说明（下，灰）
@QuickLayout
final class LifetimeStatColumnView: UIView {

	private let valueLabel = UILabel().then {
		$0.font = .bud.heavy(size: 18)
		$0.textColor = UIColor(hexString: "#6C57FF")
		$0.textAlignment = .center
	}

	private let captionLabel = UILabel().then {
		$0.font = .bud.medium(size: 14)
		$0.textColor = UIColor(hexString: "#5C5C5C")
		$0.textAlignment = .center
	}

	private let bottomLine = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#B9B9B9")
	}

	var body: Layout {
		VStack(alignment: .center, spacing: 0) {
			valueLabel
			captionLabel
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.overlay(alignment: .bottom) {
			bottomLine
				.frame(maxWidth: .infinity)
				.frame(height: 0.6)
		}
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		backgroundColor = UIColor(hexString: "#EFF1FB")
		layer.cornerRadius = 8
		layer.cornerCurve = .continuous
		// 底部描边随圆角裁剪
		clipsToBounds = true
	}

	func configure(value: String, label: String) {
		valueLabel.text = value
		captionLabel.text = label
		setNeedsLayout()
	}
}
