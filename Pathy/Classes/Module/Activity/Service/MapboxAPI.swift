//
//  MapboxAPI.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import Foundation
import CoreLocation
import BUDNetworking

// MARK: - MapboxAPI

enum MapboxAPI {
	/// 地点文本搜索（上游 Mapbox Search Box API forward 端点，覆盖 POI 名称）
	/// proximity 为偏好中心 "经度,纬度"，结果按距离加权
	case search(q: String, proximity: String?, limit: Int?)
	/// 路线规划，origin/destination 为 "经度,纬度"（Mapbox 坐标顺序 lon,lat）
	case directions(origin: String, destination: String)
}

extension MapboxAPI: Request {
	var path: String? {
		switch self {
		case .search: return "/mapbox/search"
		case .directions: return "/mapbox/directions"
		}
	}

	var method: RestAPI.Verb { .get }

	var body: RequestBody? {
		switch self {
		case .search(let q, let proximity, let limit):
			var params = ["q": q]
			if let proximity { params["proximity"] = proximity }
			if let limit { params["limit"] = "\(limit)" }
			return .params(params)
		case .directions(let origin, let destination):
			return .params(["origin": origin, "destination": destination])
		}
	}

	/// search 随用户逐字输入高频触发、directions 由生成流程统一管 HUD，都不弹全局 HUD
	var plugins: [any RestAPIPlugin] {
		let apiPlugin: PathyAPIPlugin
		switch self {
		case .search: apiPlugin = PathyAPIPlugin(showsHUD: false)
		case .directions: apiPlugin = PathyAPIPlugin(showsHUD: false)
		}
		#if DEBUG
		return [apiPlugin, RestAPIDebugLogger()]
		#else
		return [apiPlugin]
		#endif
	}
}

// MARK: - Models

/// 搜索结果中的单个地点
struct SearchPlace: Codable, Sendable {
	let name: String
	let address: String
	/// [经度, 纬度]（服务端契约顺序，勿颠倒）
	let coordinate: [Double]

	/// 数组长度不足时返回 nil（防御服务端异常数据）
	var locationCoordinate: CLLocationCoordinate2D? {
		guard coordinate.count >= 2 else { return nil }
		return CLLocationCoordinate2D(latitude: coordinate[1], longitude: coordinate[0])
	}
}

struct MapboxSearchRes: Codable, Sendable {
	/// 无结果时服务端可能返回 null，声明为可选做解码容错
	let places: [SearchPlace]?
}

/// GeoJSON LineString，coordinates 为 [lon, lat] 数组（overview=full 未抽稀）
struct RouteGeometry: Codable, Sendable {
	let type: String
	let coordinates: [[Double]]
}

/// 分段数据（= Mapbox legs[0].annotation），第 i 项对应 coordinates[i] → coordinates[i+1] 段
struct RouteAnnotation: Codable, Sendable {
	/// 每段长度，米
	let distance: [Double]
	/// 每段预计耗时，秒（红绿灯/拥堵延误已隐含在内）
	let duration: [Double]
	/// 每段预计平均速度，m/s
	let speed: [Double]
	/// 每段拥堵程度（low/moderate/heavy/severe/unknown）
	let congestion: [String]?
}

/// 路线上的交通信号灯位置（= steps[].intersections[] 中 traffic_signal == true 的路口）
struct TrafficSignal: Codable, Sendable {
	/// [经度, 纬度]
	let location: [Double]
	/// 对应 geometry.coordinates 的下标
	let geometryIndex: Int
}

struct MapboxDirectionsRes: Codable, Sendable {
	/// 路径总长度，米
	let distance: Double
	/// 当前路况预计行驶时长，秒（即该 trip 的总时长，不由用户输入）
	let duration: Double
	/// 典型路况（不考虑实时交通）时长，秒
	let durationTypical: Double?
	let geometry: RouteGeometry
	/// 分段数据；后端契约未升级时为 nil，生成退化为匀速
	let annotation: RouteAnnotation?
	/// 信号灯位置；nil 时不插入模拟停车
	let trafficSignals: [TrafficSignal]?
}
