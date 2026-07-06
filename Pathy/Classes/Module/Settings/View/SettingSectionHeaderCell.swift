//
//  SettingSectionHeaderCell.swift
//  Voca
//
//  Created by liujie on 2026/1/16.
//

import QuickLayout
import UIKit

@QuickLayout
class SettingSectionHeaderCell: UICollectionReusableView {
	static var identifier: String {
		"SettingSectionHeaderCell"
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 16)
		$0.textColor = .textPrimary
	}

	var body: Layout {
		HStack {
			titleLabel
				.padding(.vertical, 11)
			Spacer()
		}
	}

	func configure(with title: String) {
		self.titleLabel.text = title
		setNeedsLayout()
	}
}
