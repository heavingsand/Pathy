import Foundation

nonisolated enum AppGroup {
	private static var appGroupID: String {
		"group.\(Bundle.main.bundleIdentifier ?? "")"
	}
	
	static let containerURL: URL = {
		FileManager.default
			.containerURL(
				forSecurityApplicationGroupIdentifier: appGroupID
			) ?? .cachesDirectory
	}()
	static let defaults: UserDefaults = {
		guard let defaults = UserDefaults(suiteName: appGroupID) else {
			Logger.fault("[AppGroup] Failed to initialize app group user defaults, fullback to standard UserDefaults")
			return .standard
		}
		return defaults
	}()
}
