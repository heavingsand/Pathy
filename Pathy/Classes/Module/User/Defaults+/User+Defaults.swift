import Foundation
import Defaults


nonisolated extension Defaults.Keys {
	static let user = Key<User?>.init("user")

	/// 按当前登录用户隔离的 Key：实际存储 key 为 `"<name>.<uid>"`；未登录时退回裸 key。
	/// 登出/切号不清理各 uid 的数据，重新登录同一账号时原样恢复；
	/// 仅注销账号时通过 `DefaultsUserScopeMigration.purgeScopedData(forUid:)` 物理删除。
	static func userScoped<Value: Codable>(
		_ name: String,
		default defaultValue: Value
	) -> Defaults.Key<Value> {
		.init(userScopedName(name), default: defaultValue)
	}

	/// 可选值版本：无默认值的按 uid 隔离 Key。
	static func userScoped<Value: Codable>(
		_ name: String
	) -> Defaults.Key<Value?> {
		.init(userScopedName(name))
	}

	private static func userScopedName(_ name: String) -> String {
		guard let uid = Defaults[.user]?.id, !uid.isEmpty else { return name }
		return "\(name).\(uid)"
	}
}
