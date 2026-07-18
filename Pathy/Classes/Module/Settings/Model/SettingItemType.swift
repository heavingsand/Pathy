import Foundation

nonisolated enum SettingItemType: Hashable, Sendable {
	case supportEmail
	case joinDiscord
	case termOfService
	case privacyPolicy
	
	// === DEBUG类型 ==
	case copyUID
	case debugActivityType
	case debugMockActivitySave
		// === DEBUG类型 ==
}
