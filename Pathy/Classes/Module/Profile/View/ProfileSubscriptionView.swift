//
//  ProfileSubscriptionView.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import QuickLayout
import UIKit

/// 设置页顶部订阅横幅，按 SubscriptionInfo 三态渲染：
/// 未订阅（Get Pathy Pro 按钮）/ 订阅中（禁点）/ 已退订仍有效（带右箭头）。
@QuickLayout
final class ProfileSubscriptionView: UIView {

	// MARK: - Properties

	/// 未订阅 / 已退订态点击回调（外部负责弹起 Paywall），订阅中态不触发
	var onTap: (() -> Void)?

	private var info: SubscriptionInfo = .notSubscribed

	private lazy var getProButton = UIButton.bud.create(
		using: .prominentGlass()
			.normal { style in
				style.attributedTitle = Self.makeGetProText()
				style.cornerRadius = 8
				style.cornerStyle = .fixed
			}
	).then {
		$0.bud.addAction { [weak self] _ in
			self?.onTap?()
		}
	}

	/// 订阅中 / 已退订态的卡片底衬，订阅中 isEnabled = false 禁止点击
	private lazy var cardButton = UIButton.bud.create(
		using: .glass()
			.normal { style in
				style.backgroundColor = UIColor(hexString: "#EFF1FB")
				// glass 种子默认 capsule 且忽略 cornerRadius，改 fixed 保住 8
				style.cornerStyle = .fixed
				style.cornerRadius = 8
			}
	).then {
		$0.bud.addAction { [weak self] _ in
			self?.onTap?()
		}
	}

	private lazy var starImageView = UIImageView().then {
		$0.image = .profilePro
		$0.contentMode = .scaleAspectFit
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 15)
		$0.textColor = .black
		$0.text = "Pathloop Pro"
	}

	private lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.medium(size: 14)
	}

	private lazy var arrowImageView = UIImageView().then {
		$0.image = .profileNavRight
		$0.contentMode = .scaleAspectFit
	}

	// MARK: - Layout

	var body: Layout {
		switch info {
		case .notSubscribed:
			getProButton.resizable()
				.frame(height: 50)
				.padding(.horizontal, 15)
		case .subscribed, .cancelled:
			ZStack {
				cardButton.resizable()
				// 标签与图标默认不可交互，点击穿透到底层 cardButton
				HStack(spacing: 12) {
					starImageView.resizable().frame(width: 24, height: 24)
					VStack(alignment: .leading, spacing: 3) {
						titleLabel
						if subtitleLabel.text != nil {
							subtitleLabel
						}
					}
					Spacer()
					if case .cancelled = info {
						arrowImageView.resizable().frame(width: 28, height: 28)
					}
				}
				.padding(.leading, 12)
				.padding(.trailing, 8)
			}
			.frame(height: 62)
			.padding(.horizontal, 15)
		}
	}

	// 宽度轴弹性（由外部左右约束钉死），仅向 Auto Layout 上报内容高度
	override var intrinsicContentSize: CGSize {
		CGSize(
			width: UIView.noIntrinsicMetric,
			height: sizeThatFits(UIView.layoutFittingExpandedSize).height
		)
	}

	// MARK: - Public

	func update(info: SubscriptionInfo) {
		self.info = info
		switch info {
		case .notSubscribed:
			break
		case .subscribed(let since):
			subtitleLabel.textColor = UIColor(hexString: "#454545")
			subtitleLabel.text = since.map {
				"Subscribed since \(Self.dateFormatter.string(from: $0))"
			}
		case .cancelled(let until):
			subtitleLabel.textColor = UIColor(hexString: "#9E9E9E")
			subtitleLabel.text = until.map {
				"Until \(Self.dateFormatter.string(from: $0))"
			}
		}
		// 已订阅且未退订：禁止点击事件
		if case .subscribed = info {
			cardButton.isEnabled = false
		} else {
			cardButton.isEnabled = true
		}
		invalidateIntrinsicContentSize()
		setNeedsLayout()
	}

	// MARK: - Private

	/// "Sep 19, 2024" 样式，固定英文月份缩写
	private static let dateFormatter = DateFormatter().then {
		$0.dateFormat = "MMM d, yyyy"
		$0.locale = Locale(identifier: "en_US_POSIX")
	}

	/// "Get **Pathy** Pro"：Pathy 加粗混排
	private static func makeGetProText() -> NSAttributedString {
		let medium: [NSAttributedString.Key: Any] = [
			.font: UIFont.bud.medium(size: 15),
			.foregroundColor: UIColor.white,
		]
		let heavy: [NSAttributedString.Key: Any] = [
			.font: UIFont.bud.heavy(size: 15),
			.foregroundColor: UIColor.white,
		]
		let text = NSMutableAttributedString(string: "Get ", attributes: medium)
		text.append(NSAttributedString(string: "Pathloop ", attributes: heavy))
		text.append(NSAttributedString(string: "Pro", attributes: medium))
		return text
	}
}
