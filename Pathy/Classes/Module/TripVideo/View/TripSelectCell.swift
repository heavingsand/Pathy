//
//  TripSelectCell.swift
//  Pathy
//
//  Created by liujie on 2026/8/7.
//

import QuickLayout
import UIKit

/// Select trips 行：白色圆角卡片（勾选框 + 日期 + 起终点/时间两列）
@QuickLayout
final class TripSelectCell: UITableViewCell {

	static let reuseID = "TripSelectCell"

	/// 地名反查失败（空串）时的占位
	private static let unknownPlace = "Unknown"

	// MARK: - Subviews

	private lazy var cardView = UIView().then {
		$0.backgroundColor = UIColor(red: 0.93, green: 0.93, blue: 0.93, alpha: 1)
		$0.layer.cornerRadius = 12
	}

	private lazy var checkView = UIImageView().then {
		$0.contentMode = .scaleAspectFit
	}

	private lazy var dateLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#8F8F8F")
	}

	private lazy var startPlaceLabel = UILabel().then {
		$0.font = .bud.dmSansMedium(size: 15)
		$0.textColor = UIColor(hexString: "#212121")
		$0.lineBreakMode = .byTruncatingTail
	}

	private lazy var endPlaceLabel = UILabel().then {
		$0.font = .bud.dmSansMedium(size: 15)
		$0.textColor = UIColor(hexString: "#212121")
		$0.lineBreakMode = .byTruncatingTail
	}

	private lazy var arrowView = UIImageView(
		image: UIImage(named: "map-arrow-right")
	).then {
		$0.contentMode = .scaleAspectFit
	}

	private lazy var startTimeLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#8F8F8F")
	}

	private lazy var endTimeLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#8F8F8F")
	}

	// MARK: - Initialization

	override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
		super.init(style: style, reuseIdentifier: reuseIdentifier)
		selectionStyle = .none
		backgroundColor = .clear
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(alignment: .center, spacing: 10) {
			checkView.resizable().frame(width: 20, height: 20)
			VStack(alignment: .leading, spacing: 8) {
				dateLabel
				// 箭头与地名行对齐（比时间行高 3pt），列内地名/时间左对齐
				HStack(alignment: .top, spacing: 8) {
					VStack(alignment: .leading, spacing: 5) {
						startPlaceLabel
						startTimeLabel
					}
					arrowView.resizable().frame(width: 24, height: 24).offset(y: -3)
					VStack(alignment: .leading, spacing: 5) {
						endPlaceLabel
						endTimeLabel
					}
					Spacer()
				}
				.frame(maxWidth: .infinity)
			}
			.frame(maxWidth: .infinity)
		}
		.padding(.horizontal, 15)
		.padding(.vertical, 12)
		.frame(maxWidth: .infinity)
		.background {
			cardView.resizable().frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.padding(.horizontal, 16)
		.padding(.bottom, 10)
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	func configure(activity: PagedActivity, isChecked: Bool) {
		setChecked(isChecked)
		dateLabel.text = activity.startTime.map {
			DateFormatter.budMonthDayYear.string(
				from: Date(timeIntervalSince1970: TimeInterval($0))
			)
		}
		startPlaceLabel.text = Self.placeText(activity.startPlace)
		endPlaceLabel.text = Self.placeText(activity.endPlace)
		startTimeLabel.text = Self.timeText(activity.startTime)
		endTimeLabel.text = Self.timeText(activity.endTime)
		setNeedsLayout()
	}

	/// 仅刷新勾选态（内容不变，避免整行重配）
	func setChecked(_ isChecked: Bool) {
		checkView.image = UIImage(
			named: isChecked ? "map-trip-selected" : "map-trip-unselected"
		)
	}

	// MARK: - Reuse

	override func prepareForReuse() {
		super.prepareForReuse()
		checkView.image = nil
		dateLabel.text = nil
		startPlaceLabel.text = nil
		endPlaceLabel.text = nil
		startTimeLabel.text = nil
		endTimeLabel.text = nil
	}

	// MARK: - Self Sizing

	override func systemLayoutSizeFitting(
		_ targetSize: CGSize,
		withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
		verticalFittingPriority: UILayoutPriority
	) -> CGSize {
		sizeThatFits(
			CGSize(width: targetSize.width, height: .greatestFiniteMagnitude)
		)
	}

	// MARK: - Private

	private static func placeText(_ place: String?) -> String {
		guard let place, !place.isEmpty else { return unknownPlace }
		return place
	}

	private static func timeText(_ unixSeconds: Int?) -> String? {
		unixSeconds.map {
			DateFormatter.budHourMinuteMeridiem.string(
				from: Date(timeIntervalSince1970: TimeInterval($0))
			)
		}
	}
}
