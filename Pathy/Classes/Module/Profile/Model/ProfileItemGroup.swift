import Foundation

nonisolated struct ProfileItemGroup: Hashable, Sendable {
	let id: String
	let title: String
	func hash(into hasher: inout Hasher) {
		hasher.combine(id)
	}
}

nonisolated extension ProfileItemGroup {
	static let lifetime = ProfileItemGroup(
		id: "lifetime",
		title: "Lifetime"
	)
	static let appearance = ProfileItemGroup(
		id: "appearance",
		title: "Appearance"
	)
	static let supportAndFeedback = ProfileItemGroup(
		id: "supportAndFeedback",
		title: "Support & feedback"
	)
	static let legal = ProfileItemGroup(
		id: "legal",
		title: "Legal"
	)
	static let debug = ProfileItemGroup(
		id: "debug",
		title: "DEBUG"
	)
}
