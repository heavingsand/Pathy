//
//  ActivityDetailViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import CoreLocation
import Defaults
import Foundation

/// 活动详情视图模型：解码轨迹后一次性计算图表采样与统计数据
final class ActivityDetailViewModel {

	/// 图表采样点（x 为累计距离，y 为对应值，均已换算为显示单位）
	struct ChartSample {
		let x: Double
		let y: Double
	}

	// MARK: - Properties

	let activity: ActivityDetail

	/// 轨迹分段（地图渲染用）
	let clSegments: [[CLLocation]]

	/// 是否使用英制单位（沿用 MapViewModel 判定：未显式选 km/h 即英里）
	let useMiles: Bool

	/// 活动所在日 0 点 unix 秒（从首个轨迹点推导；轨迹为空时为 nil）
	let activityDayUnixSeconds: Int?

	let distanceUnit: String
	let elevationUnit: String
	let speedUnit: String

	// MARK: Header

	var title: String { activity.title }
	let formattedDistance: String
	let formattedDuration: String
	let formattedAverageSpeed: String

	// MARK: Elevation

	let elevationSamples: [ChartSample]
	let formattedElevationGain: String
	let formattedMaxElevation: String

	// MARK: Speed

	let speedSamples: [ChartSample]
	let formattedAvgMovingSpeed: String
	let formattedMaxSpeed: String
	let formattedMovingTime: String
	let formattedElapsedTime: String

	/// 图表 X 轴上限：按 GPS 点重算的累计距离（保证曲线铺满轴，
	/// 与 header 展示的服务端 distance 可能存在微小差异）
	let chartMaxX: Double

	/// 移动阈值 3 km/h（换算 m/s），低于视为停车/怠速
	private static let movingSpeedThreshold: Double = 3.0 / 3.6

	// MARK: - Fetch

	/// 拉取详情并构建视图模型（网络请求收敛在 VM 层，控制器只消费结果）
	static func fetch(activityId: String) async throws -> ActivityDetailViewModel {
		// TODO: - 当前后端轨迹点稀疏，暂用 mock 数据联调 UI（1.5s 延时观察骨架屏），联调后恢复真实请求
//		try? await Task.sleep(nanoseconds: 1_500_000_000)
//		return ActivityDetailViewModel(activity: mockActivityDetail())
		 let detail = try await ActivityService.fetchActivity(activityId: activityId)
		 return ActivityDetailViewModel(activity: detail)
	}

	// TODO: - mock 数据，联调后移除
	private static func mockActivityDetail() -> ActivityDetail {
		let startTime = Date().addingTimeInterval(-6000)
		var points: [TrackPoint] = []
		var distance = 0.0
		var previous: CLLocation?
		for index in 0..<400 {
			let t = Double(index)
			let latitude = 37.7749 + 0.0008 * sin(t / 40) + t * 0.00005
			let longitude = -122.4194 + 0.0009 * cos(t / 60) + t * 0.00003
			let speed = max(0.5, 12 + 6 * sin(t / 30) + 3 * sin(t / 7))
			let altitude = 20 + 12 * sin(t / 50) + 4 * sin(t / 13)
			let location = CLLocation(
				coordinate: .init(latitude: latitude, longitude: longitude),
				altitude: altitude,
				horizontalAccuracy: 5,
				verticalAccuracy: 5,
				course: 0,
				speed: speed,
				timestamp: startTime.addingTimeInterval(t * 15)
			)
			if let previous { distance += location.distance(from: previous) }
			previous = location
			points.append(TrackPoint(location: location, speed: speed))
		}
		let segments = [Array(points[0..<200]), Array(points[200...])]
		let encoder = JSONEncoder()
		encoder.dateEncodingStrategy = .secondsSince1970
		let data = (try? encoder.encode(segments)) ?? Data()
		return ActivityDetail(
			activityId: "mock",
			title: "Lunch Drive",
			notes: "",
			startTime: Int(startTime.timeIntervalSince1970),
			duration: 6000,
			distance: distance,
			trackImageURL: "",
			trackDataJSON: String(decoding: data, as: UTF8.self)
		)
	}

	// MARK: - Initialization

	init(activity: ActivityDetail) {
		self.activity = activity

		let segments = ActivityService.decodeTrackDataJSON(activity.trackDataJSON)
		let clSegments = segments.map { $0.map(\.clLocation) }
		self.clSegments = clSegments
		// 详情模型不含活动日期，从首个轨迹点推导（轨迹为空时未知）
		activityDayUnixSeconds = segments.first?.first?.timestamp.activityDayUnixSeconds

		let useMiles = Defaults[.user]?.speedUnit != .kmh
		self.useMiles = useMiles
		let distanceFactor = useMiles ? 1 / 1609.34 : 1 / 1000.0
		let elevationFactor = useMiles ? 3.28084 : 1.0
		let speedFactor = useMiles ? 2.237 : 3.6
		distanceUnit = useMiles ? "mi" : "km"
		elevationUnit = useMiles ? "ft" : "m"
		speedUnit = useMiles ? "mph" : "km/h"

		// 逐段内相邻点累计；段间为暂停，不计入距离/爬升/移动时长
		var totalDistance = 0.0
		var elevationGain = 0.0
		var movingSeconds = 0.0
		var elevationRaw: [(Double, Double)] = []
		var speedRaw: [(Double, Double)] = []

		for segment in clSegments {
			for (index, location) in segment.enumerated() {
				if index > 0 {
					let previous = segment[index - 1]
					totalDistance += location.distance(from: previous)
					let interval = location.timestamp.timeIntervalSince(previous.timestamp)
					if interval > 0, location.speed > Self.movingSpeedThreshold {
						movingSeconds += interval
					}
					elevationGain += max(0, location.altitude - previous.altitude)
				}
				elevationRaw.append((totalDistance, location.altitude))
				speedRaw.append((totalDistance, location.speed))
			}
		}

		let allPoints = clSegments.flatMap { $0 }
		let maxElevation = allPoints.map(\.altitude).max() ?? 0
		let maxSpeed = allPoints.map(\.speed).max() ?? 0

		chartMaxX = totalDistance * distanceFactor
		elevationSamples = Self.chartSamples(
			elevationRaw.map { ($0.0 * distanceFactor, $0.1 * elevationFactor) }
		)
		speedSamples = Self.chartSamples(
			speedRaw.map { ($0.0 * distanceFactor, $0.1 * speedFactor) }
		)

		formattedDistance = String(
			format: "%.2f %@", activity.distance * distanceFactor, distanceUnit
		)
		formattedDuration = Self.formattedDuration(activity.duration)
		let averageSpeed = activity.duration > 0 ? activity.distance / activity.duration : 0
		formattedAverageSpeed = averageSpeed > 0
			? String(format: "%.0f %@", averageSpeed * speedFactor, speedUnit)
			: "-.- \(speedUnit)"

		// 卡片统计值修正为非负（异常 GPS 采样可能产生负海拔/负速度）
		formattedElevationGain = String(
			format: "%.0f %@", max(0, elevationGain * elevationFactor), elevationUnit
		)
		formattedMaxElevation = String(
			format: "%.0f %@", max(0, maxElevation * elevationFactor), elevationUnit
		)

		let avgMovingSpeed = movingSeconds > 0 ? totalDistance / movingSeconds : 0
		formattedAvgMovingSpeed = String(
			format: "%.1f %@", max(0, avgMovingSpeed * speedFactor), speedUnit
		)
		formattedMaxSpeed = String(
			format: "%.1f %@", max(0, maxSpeed * speedFactor), speedUnit
		)
		formattedMovingTime = Self.formattedClockTime(movingSeconds)
		formattedElapsedTime = Self.formattedClockTime(activity.duration)
	}

	// MARK: - Private

	/// 生成图表采样：x 去重保证严格递增（DGCharts 要求），并降采样至 maxCount 以内
	private static func chartSamples(
		_ raw: [(Double, Double)],
		maxCount: Int = 500
	) -> [ChartSample] {
		guard raw.count > 1 else { return [] }
		let stride = max(1, raw.count / maxCount)
		var samples: [ChartSample] = []
		var lastX = -Double.infinity
		for (offset, point) in raw.enumerated() {
			let isLast = offset == raw.count - 1
			guard offset % stride == 0 || isLast else { continue }
			guard point.0 > lastX || samples.isEmpty else { continue }
			lastX = point.0
			samples.append(ChartSample(x: point.0, y: point.1))
		}
		return samples
	}

	/// "1:37:59" 式时长（时:分:秒）
	private static func formattedClockTime(_ seconds: Double) -> String {
		let total = max(0, Int(seconds.rounded()))
		return String(
			format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60
		)
	}

	/// 与首页卡片一致："Xh Ym" / "Ym Zs"
	private static func formattedDuration(_ duration: TimeInterval) -> String {
		let hours = Int(duration) / 3600
		let minutes = (Int(duration) % 3600) / 60
		let seconds = Int(duration) % 60
		if hours > 0 {
			return String(format: "%dh %dm", hours, minutes)
		}
		return String(format: "%dm %ds", minutes, seconds)
	}
}
