import Foundation

nonisolated enum ProfileItemType: Hashable, Sendable {
	case lifetime
	case units
	case supportEmail
	case joinDiscord
	case termOfService
	case privacyPolicy
	
	// === DEBUG类型 ==
	case copyUID
	case copyTDDeviceID
	case debugActivityType
	case debugMockActivitySave
	case debugMockHeatmapTracks
	case debugAnalysisService
		// === DEBUG类型 ==
}
