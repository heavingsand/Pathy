//
//  ShareActionButton.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import UIKit

/// 分享弹窗底部动作按钮：56pt 圆形图标 + 下方说明文字
@QuickLayout
final class ShareActionButton: UIView {

	// MARK: - Properties

	var onTap: (() -> Void)?

	private let circleView = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EDEEF8")
		$0.layer.cornerRadius = 28
		$0.layer.masksToBounds = true
	}

	private let iconView: UIImageView
	private let captionLabel: UILabel

	// MARK: - Initialization

	init(imageName: String, caption: String) {
		iconView = UIImageView(image: UIImage(named: imageName)).then {
			$0.contentMode = .scaleAspectFit
		}
		captionLabel = UILabel().then {
			$0.text = caption
			$0.font = .bud.roman(size: 10)
			$0.textColor = UIColor(hexString: "#43423F")
			$0.textAlignment = .center
		}
		super.init(frame: .zero)
		commonInit()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	private func commonInit() {
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 18) {
			ZStack {
				circleView.resizable().frame(width: 56, height: 56)
				iconView.resizable().frame(width: 30, height: 30)
			}
			captionLabel
		}
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}
}
