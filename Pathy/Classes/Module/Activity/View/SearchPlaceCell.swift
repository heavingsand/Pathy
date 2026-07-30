//
//  SearchPlaceCell.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import QuickLayout
import UIKit

/// 搜索结果行：圆点 + 名称/地址 + 底部分隔线
@QuickLayout
final class SearchPlaceCell: UITableViewCell {

	static let reuseID = "SearchPlaceCell"

	private var hasAddress = false
	private var showsSeparator = true

	private lazy var dotView = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#C7C7CC")
		$0.layer.cornerRadius = 4
	}

	private lazy var nameLabel = UILabel().then {
		$0.font = .bud.regular(size: 15)
		$0.textColor = UIColor(hexString: "#1C1C1E")
		$0.numberOfLines = 0
	}

	private lazy var addressLabel = UILabel().then {
		$0.font = .bud.regular(size: 12)
		$0.textColor = UIColor(hexString: "#8E8E93")
		$0.numberOfLines = 0
	}

	private lazy var separator = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EEEEEE")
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
		VStack(alignment: .leading, spacing: 0) {
			HStack(alignment: .center, spacing: 12) {
				dotView.resizable().frame(width: 8, height: 8)
				VStack(alignment: .leading, spacing: 3) {
					nameLabel
					if hasAddress {
						addressLabel
					}
				}
				Spacer()
			}
			.padding(.horizontal, 18)
			.padding(.vertical, 12)
			.frame(maxWidth: .infinity)
			if showsSeparator {
				separator
					.resizable()
					.frame(
						maxWidth: .infinity,
						minHeight: 1 / UIScreen.main.scale,
						maxHeight: 1 / UIScreen.main.scale
					)
					.padding(.horizontal, 18)
			}
		}
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	func configure(place: SearchPlace, isLast: Bool) {
		nameLabel.text = place.name
		addressLabel.text = place.address
		hasAddress = !place.address.isEmpty
		showsSeparator = !isLast
		setNeedsLayout()
	}

	// MARK: - Reuse

	override func prepareForReuse() {
		super.prepareForReuse()
		nameLabel.text = nil
		addressLabel.text = nil
		hasAddress = false
		showsSeparator = true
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
}
