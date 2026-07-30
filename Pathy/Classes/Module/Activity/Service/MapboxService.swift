//
//  MapboxService.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import Foundation
import CoreLocation
import BUDNetworking

/// Mapbox 中转接口（地点搜索 / 路线规划）
enum MapboxService {

	/// 地点文本搜索；proximity 自动取当前定位（无定位则不传，服务端不加权）
	static func fetchPlaces(query: String, limit: Int = 10) async throws -> [SearchPlace] {
		let proximity = LocationManager.shared.currentLocation.map {
			"\($0.coordinate.longitude),\($0.coordinate.latitude)"
		}
		let res: MapboxSearchRes = try await MapboxAPI
			.search(q: query, proximity: proximity, limit: limit)
			.perform()
		return res.places ?? []
	}

	/// 路线规划，返回距离（米）、时长（秒）与完整道路路径
	static func fetchDirections(
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D
	) async throws -> MapboxDirectionsRes {
		try await MapboxAPI.directions(
			origin: "\(origin.longitude),\(origin.latitude)",
			destination: "\(destination.longitude),\(destination.latitude)"
		).perform()
	}
}
