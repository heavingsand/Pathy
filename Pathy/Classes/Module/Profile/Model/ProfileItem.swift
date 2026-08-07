import Defaults
import UIKit

nonisolated struct ProfileItem: Hashable, Sendable {
	let type: ProfileItemType
	let image: ImageResource
	let title: String
	let showTopLine: Bool
	/// 是否显示卡片底部描边（0.6pt #B9B9B9）
	let showBottomLine: Bool
	let rightImage: ImageResource?
	let desc: String?
	let tintColor: UIColor?
	let cornerRadii: CornerRadii
	init(
		type: ProfileItemType,
		image: ImageResource,
		title: String,
		cornerRadii: CornerRadii = .init(top: 8, bottom: 8),
		rightImage: ImageResource? = nil,
		showTopLine: Bool = true,
		showBottomLine: Bool = false,
		desc: String? = nil,
		tintColor: UIColor? = nil
	) {
		self.type = type
		self.image = image
		self.title = title
		self.cornerRadii = cornerRadii
		self.showTopLine = showTopLine
		self.showBottomLine = showBottomLine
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

extension ProfileItem {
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

extension ProfileItem {

	/// Lifetime 占位 item：仅作 diffable identifier，内容由 ProfileLifetimeCell 渲染
	static var lifetime: [ProfileItem] {
		[
			ProfileItem(
				type: .lifetime,
				image: .profileUnits,
				title: "",
				showTopLine: false
			)
		]
	}

	static var appearance: [ProfileItem] {
		// 未设置时与全 App 判定一致（nil 视为英里）
		let unit: SpeedUnit = Defaults[.user]?.speedUnit != .kmh ? .mph : .kmh
		return [
			ProfileItem(
				type: .units,
				image: .profileUnits,
				title: "Units",
				rightImage: .profileNavRight,
				showTopLine: false,
				showBottomLine: true,
				desc: unit.rawValue
			)
		]
	}

	static var supportAndFeedback: [ProfileItem] {
		[
			ProfileItem(
				type: .supportEmail,
				image: .profileSupportEmail,
				title: "Support Email",
				cornerRadii: .init(top: 8, bottom: 0),
				showTopLine: false
			),
			ProfileItem(
				type: .joinDiscord,
				image: .profileJoinDiscord,
				title: "Join Discord",
				cornerRadii: .init(top: 0, bottom: 8)
			)
		]
	}

	static var legal: [ProfileItem] {
		[
			ProfileItem(
				type: .termOfService,
				image: .profileTermOfService,
				title: "Term of Service",
				cornerRadii: .init(top: 8, bottom: 0),
				showTopLine: false
			),
			ProfileItem(
				type: .privacyPolicy,
				image: .profilePrivacyPolicy,
				title: "Privacy Policy",
				cornerRadii: .init(top: 0, bottom: 8)
			),
		]
	}
	
	#if DEBUG
	static var debug: [ProfileItem] {
		// 当前录制活动类型覆盖值（nil = 跟随用户设置的载具类型）
		let activityTypeDesc = Defaults[.debugActivityTypeOverride]
			.flatMap(ActivityType.init(rawValue:))?.displayName ?? "跟随用户设置"
		return [
			ProfileItem.init(
				type: .copyUID,
				image: .profilePrivacyPolicy,
				title: "复制用户id",
				cornerRadii: .init(top: 8, bottom: 0),
				showTopLine: false
			),
			ProfileItem.init(
				type: .copyTDDeviceID,
				image: .profilePrivacyPolicy,
				title: "复制数数设备id",
				cornerRadii: .init(top: 0, bottom: 0)
			),
			ProfileItem.init(
				type: .debugActivityType,
				image: .profilePrivacyPolicy,
				title: "定位活动类型",
				cornerRadii: .init(top: 0, bottom: 0),
				desc: activityTypeDesc
			),
			ProfileItem.init(
				type: .debugMockActivitySave,
				image: .profilePrivacyPolicy,
				title: "Mock 保存轨迹",
				cornerRadii: .init(top: 0, bottom: 0),
				desc: Defaults[.debugMockActivitySave] ? "开" : "关"
			),
			ProfileItem.init(
				type: .debugMockHeatmapTracks,
				image: .profilePrivacyPolicy,
				title: "Mock 热力轨迹(100条)",
				cornerRadii: .init(top: 0, bottom: 0),
				desc: Defaults[.debugMockHeatmapTracks] ? "开" : "关"
			),
			ProfileItem.init(
				type: .debugAnalysisService,
				image: .profilePrivacyPolicy,
				title: "数数埋点 DEBUG 模式",
				cornerRadii: .init(top: 0, bottom: 8),
				desc: Defaults[.analysisServiceDebug] ? "开" : "关"
			),
		]
	}
	#endif
}
