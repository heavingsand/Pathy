//
//  TrackPoint.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import CoreLocation
import Foundation

/// 轨迹采样点，`trackDataJSON` 的持久化单元（编码为 `[[TrackPoint]]`，外层为暂停切分的分段）
struct TrackPoint: Codable, Sendable {
	let latitude: Double
	let longitude: Double
	let timestamp: Date
	let speed: Double
	let altitude: Double
	let horizontalAccuracy: Double
	let verticalAccuracy: Double

	init(location: CLLocation, speed: Double) {
		latitude = location.coordinate.latitude
		longitude = location.coordinate.longitude
		timestamp = location.timestamp
		self.speed = speed
		altitude = location.altitude
		horizontalAccuracy = location.horizontalAccuracy
		verticalAccuracy = location.verticalAccuracy
	}
}

extension TrackPoint {
	/// 仅经纬度，供只需要几何的场景（热力渲染、取景）使用，避免建 CLLocation 对象
	var coordinate: CLLocationCoordinate2D {
		CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
	}

	/// 还原为 CLLocation，供地图轨迹渲染与距离计算复用
	var clLocation: CLLocation {
		CLLocation(
			coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
			altitude: altitude,
			horizontalAccuracy: horizontalAccuracy,
			verticalAccuracy: verticalAccuracy,
			course: -1,
			speed: speed,
			timestamp: timestamp
		)
	}
}
