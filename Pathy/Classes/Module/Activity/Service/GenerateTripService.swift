//
//  GenerateTripService.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import Foundation
import CoreLocation

/// 模拟行程轨迹生成：按 Mapbox 分段耗时插值（拥堵慢、畅通快），
/// 信号灯位置插入模拟停车，产出与真实录制口径一致的轨迹点
enum GenerateTripService {

	struct GeneratedTrip {
		/// 单段轨迹点（altitude 为 0，海拔由调用方另行填充）
		let locations: [CLLocation]
		let startDate: Date
		/// 总时长（含模拟停车），秒
		let duration: Double
		/// 路径总长度，米
		let distance: Double
	}

	/// 与真实录制一致：driving 距离过滤 10m、GPS 1Hz
	private static let minimumRecordDistance: CLLocationDistance = 10
	private static let sampleInterval: TimeInterval = 1
	/// TrackPoint 的 speed 必须为有限正数，低速段下限
	private static let minimumSpeed: Double = 0.5
	/// 随机在约四成信号灯处停车，每次停 10~40s
	private static let signalStopProbability = 0.4
	private static let signalStopDuration: ClosedRange<TimeInterval> = 10...40

	// MARK: - Public

	static func makeTrip(route: MapboxDirectionsRes, departure: DepartureTime) -> GeneratedTrip {
		let coords = route.geometry.coordinates.compactMap { pair -> CLLocationCoordinate2D? in
			guard pair.count >= 2 else { return nil }
			return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
		}

		let (durations, speeds) = segmentTimeline(route: route, coords: coords)
		let stops = signalStops(route: route, segmentCount: durations.count)
		let totalDuration = durations.reduce(0, +) + stops.values.reduce(0, +)
		let startDate = resolveStartDate(departure: departure, totalDuration: totalDuration)

		guard coords.count >= 2 else {
			// 防御：路径异常时退化为单点（create 侧有单点兜底逻辑）
			let single = coords.first.map {
				makeLocation(coordinate: $0, speed: minimumSpeed, timestamp: startDate)
			}
			return GeneratedTrip(
				locations: single.map { [$0] } ?? [],
				startDate: startDate,
				duration: totalDuration,
				distance: route.distance
			)
		}

		var locations: [CLLocation] = []
		var lastEmitted: CLLocation?

		/// 距上一保留点 >= 10m 才入轨（force 用于首末点）
		func emit(_ coordinate: CLLocationCoordinate2D, speed: Double, at offset: TimeInterval, force: Bool = false) {
			let location = makeLocation(
				coordinate: coordinate,
				speed: speed,
				timestamp: startDate.addingTimeInterval(offset)
			)
			if !force, let last = lastEmitted,
				location.distance(from: last) < minimumRecordDistance {
				return
			}
			locations.append(location)
			lastEmitted = location
		}

		emit(coords[0], speed: speeds[0], at: 0, force: true)

		// 沿含停车的时间轴 1Hz 推进，段内按耗时比例线性插值
		var elapsed: TimeInterval = 0
		var nextSampleTime = sampleInterval
		for index in 0..<durations.count {
			if index > 0, let dwell = stops[index] {
				// 红绿灯停车：时间空洞，不发点（真实录制静止时同样无新点）
				elapsed += dwell
				nextSampleTime = elapsed + sampleInterval
			}
			let segmentStart = elapsed
			let segmentEnd = elapsed + durations[index]
			while nextSampleTime < segmentEnd {
				let ratio = durations[index] <= 0
					? 1
					: (nextSampleTime - segmentStart) / durations[index]
				let coordinate = CLLocationCoordinate2D(
					latitude: coords[index].latitude
						+ (coords[index + 1].latitude - coords[index].latitude) * ratio,
					longitude: coords[index].longitude
						+ (coords[index + 1].longitude - coords[index].longitude) * ratio
				)
				emit(coordinate, speed: speeds[index], at: nextSampleTime)
				nextSampleTime += sampleInterval
			}
			elapsed = segmentEnd
		}

		// 末点必发（elapsed 此时 = 总时长，含全部停车空洞）
		emit(coords[coords.count - 1], speed: speeds[speeds.count - 1], at: elapsed, force: true)

		return GeneratedTrip(
			locations: locations,
			startDate: startDate,
			duration: totalDuration,
			distance: route.distance
		)
	}

	// MARK: - Private

	/// 每段（coordinates[i] → [i+1]）的耗时与速度；
	/// annotation 缺失或长度不匹配时退化为按段长比例分摊总时长的匀速
	private static func segmentTimeline(
		route: MapboxDirectionsRes,
		coords: [CLLocationCoordinate2D]
	) -> (durations: [Double], speeds: [Double]) {
		let segmentCount = max(coords.count - 1, 0)
		guard segmentCount > 0 else { return ([], []) }

		if let annotation = route.annotation,
			annotation.duration.count == segmentCount,
			annotation.speed.count == segmentCount {
			return (
				annotation.duration,
				annotation.speed.map { max($0, minimumSpeed) }
			)
		}

		// 退化匀速：按段长比例分摊 route.duration
		let lengths = (0..<segmentCount).map { index -> Double in
			CLLocation(latitude: coords[index].latitude, longitude: coords[index].longitude)
				.distance(from: CLLocation(
					latitude: coords[index + 1].latitude,
					longitude: coords[index + 1].longitude
				))
		}
		let totalLength = max(lengths.reduce(0, +), 1)
		let baseSpeed = max(route.distance / max(route.duration, 1), minimumSpeed)
		let durations = lengths.map { $0 / totalLength * route.duration }
		return (durations, Array(repeating: baseSpeed, count: segmentCount))
	}

	/// 随机挑选部分信号灯插入停车：geometryIndex（到达该坐标时） → 停留秒数
	private static func signalStops(
		route: MapboxDirectionsRes,
		segmentCount: Int
	) -> [Int: TimeInterval] {
		var stops: [Int: TimeInterval] = [:]
		for signal in route.trafficSignals ?? [] {
			guard
				signal.geometryIndex > 0,
				signal.geometryIndex < segmentCount,
				Double.random(in: 0..<1) < signalStopProbability
			else { continue }
			stops[signal.geometryIndex] = TimeInterval.random(in: signalStopDuration)
		}
		return stops
	}

	/// Now = 行程刚结束；Custom = 所选时间，结束时刻越过当前时整体回退
	/// （服务端拒绝「开始时间 + 时长 > 当前」的创建请求）
	private static func resolveStartDate(departure: DepartureTime, totalDuration: Double) -> Date {
		let now = Date()
		switch departure {
		case .now:
			return now.addingTimeInterval(-totalDuration)
		case .custom(let date):
			if date.addingTimeInterval(totalDuration) > now {
				return now.addingTimeInterval(-totalDuration)
			}
			return date
		}
	}

	/// 完整 designated init：精度字段给小值，保证不被 create 的速度修补逻辑丢点
	private static func makeLocation(
		coordinate: CLLocationCoordinate2D,
		speed: Double,
		timestamp: Date
	) -> CLLocation {
		CLLocation(
			coordinate: coordinate,
			altitude: 0,
			horizontalAccuracy: 5,
			verticalAccuracy: 5,
			course: -1,
			speed: max(speed, minimumSpeed),
			timestamp: timestamp
		)
	}
}
