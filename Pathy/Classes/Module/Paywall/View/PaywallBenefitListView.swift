//
//  PaywallBenefitListView.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit
import QuickLayout

/// 会员权益列表：无试用套餐选中时的中部内容，全静态三行
@QuickLayout
final class PaywallBenefitListView: UIView {

	// MARK: - Properties

	private lazy var driveIconView = Self.makeIconView()
	private lazy var mapsIconView = Self.makeIconView()
	private lazy var historyIconView = Self.makeIconView()

	private lazy var driveTitleLabel = Self.makeTitleLabel("Drive In, Map Out")
	private lazy var mapsTitleLabel = Self.makeTitleLabel("Beautiful Route Maps")
	private lazy var historyTitleLabel = Self.makeTitleLabel("Your Full Driving History")

	private lazy var driveDescLabel = Self.makeDescLabel(
		"Just drive — your route, speed, and time are recorded automatically."
	)
	private lazy var mapsDescLabel = Self.makeDescLabel(
		"Each drive becomes a route map you can look back on."
	)
	private lazy var historyDescLabel = Self.makeDescLabel(
		"Every trip organized by day, ready to revisit anytime."
	)

	// MARK: - Lifecycle

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			HStack(alignment: .top, spacing: 14) {
				driveIconView.resizable().frame(width: 24, height: 24)
				VStack(alignment: .leading, spacing: 2) {
					driveTitleLabel
					driveDescLabel.fixedSize(axis: .vertical)
				}
			}
			.frame(height: 84, alignment: .top)
			HStack(alignment: .top, spacing: 14) {
				mapsIconView.resizable().frame(width: 24, height: 24)
				VStack(alignment: .leading, spacing: 2) {
					mapsTitleLabel
					mapsDescLabel.fixedSize(axis: .vertical)
				}
			}
			.frame(height: 84, alignment: .top)
			HStack(alignment: .top, spacing: 14) {
				historyIconView.resizable().frame(width: 24, height: 24)
				VStack(alignment: .leading, spacing: 2) {
					historyTitleLabel
					historyDescLabel
				}
			}
		}
	}

	// MARK: - Private

	private static func makeIconView() -> UIImageView {
		UIImageView().then {
			$0.image = UIImage(named: "paywall-checkmark")
			$0.contentMode = .scaleAspectFit
		}
	}

	private static func makeTitleLabel(_ text: String) -> UILabel {
		UILabel().then {
			$0.font = .bud.medium(size: 19)
			$0.textColor = UIColor(hexString: "#505050")
			$0.text = text
		}
	}

	private static func makeDescLabel(_ text: String) -> UILabel {
		UILabel().then {
			$0.font = .bud.roman(size: 16)
			$0.textColor = UIColor(hexString: "#A1A1A1")
			$0.numberOfLines = 0
			$0.text = text
		}
	}
}
