import Defaults
import UIKit

nonisolated struct SettingItem: Hashable, Sendable {
	let type: SettingItemType
	let image: ImageResource
	let title: String
	let showTopLine: Bool
	let rightImage: ImageResource?
	let desc: String?
	let tintColor: UIColor?
	let cornerRadii: CornerRadii
	init(
		type: SettingItemType,
		image: ImageResource,
		title: String,
		cornerRadii: CornerRadii = .init(top: 8, bottom: 8),
		rightImage: ImageResource? = nil,
		showTopLine: Bool = true,
		desc: String? = nil,
		tintColor: UIColor? = nil
	) {
		self.type = type
		self.image = image
		self.title = title
		self.cornerRadii = cornerRadii
		self.showTopLine = showTopLine
		self.desc = desc
		self.tintColor = tintColor
		self.rightImage = rightImage
	}

	func hash(into hasher: inout Hasher) {
		hasher.combine(type)
	}

	struct CornerRadii: Equatable {
		var top: CGFloat
		var bottom: CGFloat
	}
}

extension SettingItem {
	var corners: CACornerMask {
		if cornerRadii.top > 0 {
			if cornerRadii.bottom > 0 {
				return [
					.layerMinXMinYCorner,
					.layerMaxXMinYCorner,
					.layerMinXMaxYCorner,
					.layerMaxXMaxYCorner,
				]
			}

			return [
				.layerMinXMinYCorner,
				.layerMaxXMinYCorner,
			]
		}
		if cornerRadii.bottom > 0 {
			return [
				.layerMinXMaxYCorner,
				.layerMaxXMaxYCorner,
			]
		}

		return []
	}
}

extension SettingItem {

	static var supportAndFeedback: [SettingItem] {
		[
			SettingItem(
				type: .supportEmail,
				image: .settingsSupportEmail,
				title: "Support Email",
				cornerRadii: .init(top: 8, bottom: 0),
				showTopLine: false
			),
			SettingItem(
				type: .joinDiscord,
				image: .settingsJoinDiscord,
				title: "Join Discord",
				cornerRadii: .init(top: 0, bottom: 8)
			)
		]
	}

	static var legal: [SettingItem] {
		[
			SettingItem(
				type: .termOfService,
				image: .settingsTermOfService,
				title: "Term of Service",
				cornerRadii: .init(top: 8, bottom: 0),
				showTopLine: false
			),
			SettingItem(
				type: .privacyPolicy,
				image: .settingsPrivacyPolicy,
				title: "Privacy Policy",
				cornerRadii: .init(top: 0, bottom: 8)
			),
		]
	}
	
	static var debug: [SettingItem] {
		// 当前录制活动类型覆盖值（nil = 跟随用户设置的载具类型）
		let activityTypeDesc = Defaults[.debugActivityTypeOverride]
			.flatMap(ActivityType.init(rawValue:))?.displayName ?? "跟随用户设置"
		return [
			SettingItem.init(
				type: .copyUID,
				image: .settingsPrivacyPolicy,
				title: "复制用户id",
				cornerRadii: .init(top: 8, bottom: 0),
				showTopLine: false
			),
			SettingItem.init(
				type: .debugActivityType,
				image: .settingsPrivacyPolicy,
				title: "定位活动类型",
				cornerRadii: .init(top: 0, bottom: 0),
				desc: activityTypeDesc
			),
			SettingItem.init(
				type: .debugMockActivitySave,
				image: .settingsPrivacyPolicy,
				title: "Mock 保存轨迹",
				cornerRadii: .init(top: 0, bottom: 8),
				desc: Defaults[.debugMockActivitySave] ? "开" : "关"
			),
		]
	}
}
