//
//  PaywallTimelineView.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit
import QuickLayout

/// 试用扣费路径时间线：Today / In 2 Days / In 3 Days 三个节点，
/// 左侧竖向轨道，尾段浅色收尾；仅第三条描述（扣费日期）动态。
@QuickLayout
final class PaywallTimelineView: UIView {

	// MARK: - Properties

	private static let trackColor = UIColor(hexString: "#6A6FF4")
	private static let trackTailColor = UIColor(hexString: "#E4E8F6")

	private lazy var trackView = UIView().then {
		$0.backgroundColor = Self.trackColor
		$0.layer.cornerRadius = 7
		$0.layer.cornerCurve = .continuous
	}

	private lazy var trackTailView = UIView().then {
		$0.backgroundColor = Self.trackTailColor
		$0.layer.cornerRadius = 7
		$0.layer.cornerCurve = .continuous
	}

	private lazy var unlockCircleView = Self.makeCircleView()
	private lazy var bellCircleView = Self.makeCircleView()
	private lazy var crownCircleView = Self.makeCircleView()

	private lazy var unlockIconView = Self.makeIconView(named: "paywall-unlock")
	private lazy var bellIconView = Self.makeIconView(named: "paywall-bell")
	private lazy var crownIconView = Self.makeIconView(named: "paywall-crown")

	private lazy var todayTitleLabel = Self.makeTitleLabel("Today")
	private lazy var reminderTitleLabel = Self.makeTitleLabel("In 2 Days - Reminder")
	private lazy var billingTitleLabel = Self.makeTitleLabel("In 3 Days - Billing Starts")

	private lazy var todayDescLabel = Self.makeDescLabel(
		"Unlock full access to drive tracking, route maps, and your complete driving history — free for 3 days."
	)
	private lazy var reminderDescLabel = Self.makeDescLabel(
		"We'll send you a reminder that your trial is ending soon."
	)
	private lazy var billingDescLabel = Self.makeDescLabel("")

	// MARK: - Lifecycle

	var body: Layout {
		ZStack(alignment: .topLeading) {
			VStack(spacing: 0) {
				trackView.resizable().frame(width: 14, height: 173)
				trackTailView.resizable().frame(width: 14, height: 69)
			}
			.padding(.top, 8)
			.padding(.leading, 10)
			VStack(alignment: .leading, spacing: 0) {
				HStack(alignment: .top, spacing: 15) {
					ZStack {
						unlockCircleView.resizable()
						unlockIconView.resizable().frame(width: 24, height: 24)
					}
					.frame(width: 33, height: 33)
					VStack(alignment: .leading, spacing: 4) {
						todayTitleLabel
						todayDescLabel.fixedSize(axis: .vertical)
					}
				}
				.frame(height: 83, alignment: .top)
				HStack(alignment: .top, spacing: 15) {
					ZStack {
						bellCircleView.resizable()
						bellIconView.resizable().frame(width: 24, height: 24)
					}
					.frame(width: 33, height: 33)
					VStack(alignment: .leading, spacing: 4) {
						reminderTitleLabel
						reminderDescLabel.fixedSize(axis: .vertical)
					}
				}
				.frame(height: 83, alignment: .top)
				HStack(alignment: .top, spacing: 15) {
					ZStack {
						crownCircleView.resizable()
						crownIconView.resizable().frame(width: 24, height: 24)
					}
					.frame(width: 33, height: 33)
					VStack(alignment: .leading, spacing: 4) {
						billingTitleLabel
						billingDescLabel
					}
				}
			}
		}
	}

	// MARK: - Public

	func configure(billingDateText: String) {
		billingDescLabel.attributedText = Self.makeDescText(
			"You'll be charged on \(billingDateText) unless you cancel anytime before."
		)
		invalidateIntrinsicContentSize()
		setNeedsLayout()
	}

	// MARK: - Private

	private static func makeCircleView() -> UIView {
		UIView().then {
			$0.backgroundColor = trackColor
			$0.layer.cornerRadius = 16.5
		}
	}

	private static func makeIconView(named name: String) -> UIImageView {
		UIImageView().then {
			$0.image = UIImage(named: name)
			$0.contentMode = .scaleAspectFit
		}
	}

	private static func makeTitleLabel(_ text: String) -> UILabel {
		UILabel().then {
			$0.font = .bud.medium(size: 20)
			$0.textColor = UIColor(hexString: "#505050")
			$0.text = text
		}
	}

	private static func makeDescLabel(_ text: String) -> UILabel {
		UILabel().then {
			$0.numberOfLines = 0
			$0.attributedText = makeDescText(text)
		}
	}

	/// 描述文案：16pt / 18pt 行高（设计稿指定的紧凑行距）
	private static func makeDescText(_ string: String) -> NSAttributedString {
		let paragraph = NSMutableParagraphStyle()
		paragraph.minimumLineHeight = 18
		paragraph.maximumLineHeight = 18
		return NSAttributedString(
			string: string,
			attributes: [
				.font: UIFont.bud.roman(size: 16),
				.foregroundColor: UIColor(hexString: "#A1A1A1"),
				.paragraphStyle: paragraph,
			]
		)
	}
}
