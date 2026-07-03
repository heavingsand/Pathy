import Foundation

public nonisolated enum RequestBody: @unchecked Sendable {
    case plain
    case params([String: String]?)
    case payload([String: Any]?)
    case data(Data)
}

public extension RequestBody {
	static func codable<T: Codable>(_ data: T) -> Self? {
		if let data = try? JSONEncoder().encode(data), let json = try? JSONSerialization.jsonObject(
			with: data
		) as? [String: Any] {
			return .payload(json)
		}
		return nil 
	}
}
