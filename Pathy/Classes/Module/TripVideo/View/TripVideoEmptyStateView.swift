//
//  TripVideoEmptyStateView.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import QuickLayout
import Then
import UIKit

/// 足迹视频模块的列表空状态：标题 + 灰色说明（History / Select trips 共用）
@QuickLayout
final class TripVideoEmptyStateView: UIView {

	// MARK: - Subviews

	private let titleLabel = UILabel().then {
		$0.font = .bud.dmSansSemiBold(size: 15)
		$0.textColor = UIColor(hexString: "#212121")
		$0.textAlignment = .center
	}

	private let messageLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 13)
		$0.textColor = UIColor(hexString: "#8F8F8F")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	// MARK: - Layout

	var body: Layout {
		VStack(alignment: .center, spacing: 10) {
			titleLabel
			messageLabel.constrainedSize(maxWidth: 290)
		}
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Initialization

	init(title: String, message: String) {
		super.init(frame: .zero)
		titleLabel.text = title
		messageLabel.text = message
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}
}
