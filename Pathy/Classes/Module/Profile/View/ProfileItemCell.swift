//
//  ProfileItemCell.swift
//  Voca
//
//  Created by liujie on 2026/1/16.
//

import QuickLayout
import SwiftUI
import UIKit

@QuickLayout
final class ProfileItemCell: UICollectionViewCell {
	static var identifier: String {
		"ProfileItemCell"
	}
	private var item: ProfileItem?

	private lazy var imgView = UIImageView().then {
		$0.contentMode = .scaleAspectFit
	}
	
	override var isHighlighted: Bool {
		didSet {
			// 带 desc 的行默认不可点（如 DEBUG 状态行），units 行例外
			guard let item, item.desc == nil || item.type == .units else { return }
			let alpha: CGFloat = isHighlighted ? 0.5 : 1.0
			UIView
				.animate(
					withDuration: 0.25,
					delay: 0,
					options: [.beginFromCurrentState, .allowUserInteraction]) {
						self.alpha = alpha
					}
		}
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.medium(size: 15)
		$0.textColor = .textPrimary
	}

	private lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.medium(size: 15)
		$0.textColor = .textPrimary
	}
	private lazy var rightArrowImageView = UIImageView().then {
		$0.image = .profileNavRight
		$0.contentMode = .scaleAspectFit
	}
	private lazy var divider = UIView().then {
		$0.backgroundColor = UIColor(red: 0.73, green: 0.73, blue: 0.73, alpha: 1)
	}

	private lazy var bottomDivider = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#B9B9B9")
	}

	private lazy var rightImageView = UIImageView().then {
		$0.contentMode = .scaleAspectFit
	}
	var body: QuickLayout.Layout {
		QuickLayoutBridge.HStack(spacing: 12) {
			if let item {
				imgView
					.frame(width: 24, height: 24)
				titleLabel
				Spacer()
				HStack(spacing: 5) {
					if item.desc != nil {
						subtitleLabel
							.padding(.leading, 24)
						if item.rightImage != nil {
							rightImageView
						}
					} else {
						if item.rightImage != nil {
							rightImageView
						}
						rightArrowImageView
					}
				}
				
			}
		}
		.padding(EdgeInsets.init(top: 15, leading: 12, bottom: 15, trailing: 8))
		.overlay(alignment: .top) {
			if item?.showTopLine == true {
				divider
					.frame(maxWidth: .infinity)
					.frame(height: 0.6)
			}
		}
		.overlay(alignment: .bottom) {
			if item?.showBottomLine == true {
				bottomDivider
					.frame(maxWidth: .infinity)
					.frame(height: 0.6)
			}
		}
	}

	func configure(
		with item: ProfileItem
	) {
		self.item = item
		contentView.backgroundColor = UIColor(red: 0.94, green: 0.95, blue: 0.98, alpha: 1)

		contentView.layer.cornerCurve = .continuous
		contentView.layer.cornerRadius = 8
		contentView.layer.maskedCorners = item.corners
		contentView.clipsToBounds = true
		let tintColor = item.tintColor ?? .textPrimary
		imgView.image = UIImage(resource: item.image)

		titleLabel.textColor = tintColor
		titleLabel.text = item.title
		subtitleLabel.textColor = item.tintColor ?? UIColor(hexString: "#5C5C5C")
		subtitleLabel.text = item.desc
		rightImageView.image = item.rightImage.flatMap({ UIImage(resource: $0) })
		setNeedsLayout()
	}
//	override func prepareForReuse() {
//		super.prepareForReuse()
//		titleLabel.text = nil
//		subtitleLabel.text = nil
//		rightArrowImageView.image = nil
//		rightImageView.image = nil
//	}
}
//
//#Preview {
//	UserItemCell().then {
//		$0
//			.configure(
//				with: .init(
//					type: .learningLanguage,
//					image: .userLearningLanguage,
//					title: "学习语言",
//					desc: "中文"
//				)
//			)
//	}
//}
