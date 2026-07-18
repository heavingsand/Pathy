import Foundation

nonisolated struct SettingItemGroup: Hashable, Sendable {
	let id: String
	let title: String
	func hash(into hasher: inout Hasher) {
		hasher.combine(id)
	}
}

nonisolated extension SettingItemGroup {
	static let supportAndFeedback = SettingItemGroup(
		id: "supportAndFeedback",
		title: "Support & feedback"
	)
	static let legal = SettingItemGroup(
		id: "legal",
		title: "Legal"
	)
	static let debug = SettingItemGroup(
		id: "debug",
		title: "DEBUG"
	)
}
