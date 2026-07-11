import Foundation

struct User: Codable, Sendable {
	var id: String
	var token: String
	/// 车辆类型（新手引导配置）
	var vehicleType: VehicleType?
	/// 速度单位（新手引导配置）
	var speedUnit: SpeedUnit?
}
