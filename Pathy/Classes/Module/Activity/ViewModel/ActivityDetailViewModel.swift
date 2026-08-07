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

	/// 速度档位占比（label 带单位，percent 已取整且合计 100）
	struct SpeedBucketShare {
		let label: String
		let percent: Int
	}

	/// 速度分布档位配置（边界为显示单位，n 个边界分 n+1 档）
	private struct SpeedBucketConfig {
		let boundaries: [Double]
		let unit: String

		static func standard(useMiles: Bool) -> SpeedBucketConfig {
			useMiles
				? SpeedBucketConfig(boundaries: [50, 80, 110], unit: "mph")
				: SpeedBucketConfig(boundaries: [80, 130, 180], unit: "km/h")
		}

		func label(at index: Int) -> String {
			if index == 0 { return "< \(Int(boundaries[0])) \(unit)" }
			if index == boundaries.count { return ">\(Int(boundaries[index - 1])) \(unit)" }
			return "\(Int(boundaries[index - 1]))-\(Int(boundaries[index])) \(unit)"
		}
	}

	// MARK: - Properties

	let activity: ActivityDetail

	/// 轨迹分段（地图渲染用）
	let clSegments: [[CLLocation]]

	/// 有效采样点总数（与详情页"数据不足"判断口径一致：分段原始点数之和）
	var trackPointCount: Int { clSegments.reduce(0) { $0 + $1.count } }
	/// 是否有可回放的轨迹（采样点 >= 2）
	var hasPlayableTrack: Bool { trackPointCount >= 2 }

	/// 是否使用英制单位（沿用 MapViewModel 判定：未显式选 km/h 即英里）
	let useMiles: Bool

	/// 活动所在日 0 点 unix 秒（从首个轨迹点推导；轨迹为空时为 nil）
	let activityDayUnixSeconds: Int?

	let distanceUnit: String
	let elevationUnit: String
	let speedUnit: String

	// MARK: Header

	var title: String { activity.title }
	/// 行程开始时间（用户点击开始记录时刻，"June 17, 4:12 PM"；服务端未返回时为 nil）
	let formattedStartTime: String?
	let formattedDistance: String
	let formattedDuration: String
	let formattedAverageSpeed: String
	let formattedTopSpeed: String
	/// 最高速度数值（显示单位，非负；分享卡速度图刻度用）
	let topSpeedValue: Double

	// MARK: Elevation

	let elevationSamples: [ChartSample]
	let formattedElevationGain: String
	let formattedMaxElevation: String

	// MARK: Speed

	let speedSamples: [ChartSample]
	/// 速度分布档位占比；数据不足（采样点<2 / 距离<0.1 / 时长<3s）时为 nil
	let speedBuckets: [SpeedBucketShare]?

	/// 图表 X 轴上限：按 GPS 点重算的累计距离（保证曲线铺满轴，
	/// 与 header 展示的服务端 distance 可能存在微小差异）
	let chartMaxX: Double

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
		let decodedSegments = segments.map { $0.map(\.clLocation) }
		// 读取时剔除孤立速度尖刺（只替换坏点，其余原样；位置/海拔/时间戳不动）：
		// clSegments 是图表、Top Speed、分布、回放 HUD、分享卡的共同数据源，
		// 在源头替换 speed，全部消费方同源拿到干净数据；服务端原始数据不动。
		// 达人包行程全部由 GenerateTripService 合成，受动力学约束天然干净，
		// 跳过针对真实 GPS 坏点的极端数据处理，速度原样使用
		let speedsBySegment = SubscriptionManager.isExpert
			? decodedSegments.map { $0.map(\.speed) }
			: decodedSegments.map(Self.despikedSpeeds)
		let clSegments = zip(decodedSegments, speedsBySegment).map { segment, speeds in
			zip(segment, speeds).map { location, speed in
				CLLocation(
					coordinate: location.coordinate,
					altitude: location.altitude,
					horizontalAccuracy: location.horizontalAccuracy,
					verticalAccuracy: location.verticalAccuracy,
					course: location.course,
					speed: speed,
					timestamp: location.timestamp
				)
			}
		}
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

		// 逐段内相邻点累计；段间为暂停，不计入距离/爬升
		var totalDistance = 0.0
		var elevationGain = 0.0
		var elevationRaw: [(Double, Double)] = []
		var speedRaw: [(Double, Double)] = []

		for (segmentIndex, segment) in clSegments.enumerated() {
			for (index, location) in segment.enumerated() {
				if index > 0 {
					let previous = segment[index - 1]
					totalDistance += location.distance(from: previous)
					elevationGain += max(0, location.altitude - previous.altitude)
				}
				elevationRaw.append((totalDistance, location.altitude))
				speedRaw.append((totalDistance, speedsBySegment[segmentIndex][index]))
			}
		}

		let allPoints = clSegments.flatMap { $0 }
		let maxElevation = allPoints.map(\.altitude).max() ?? 0
		let maxSpeed = speedsBySegment.flatMap { $0 }.max() ?? 0

		chartMaxX = totalDistance * distanceFactor
		elevationSamples = Self.chartSamples(
			elevationRaw.map { ($0.0 * distanceFactor, $0.1 * elevationFactor) }
		)
		speedSamples = Self.chartSamples(
			Self.smoothedForChart(speedRaw).map { ($0.0 * distanceFactor, $0.1 * speedFactor) }
		)

		formattedStartTime = activity.startTime.map {
			Self.startTimeFormatter.string(from: Date(timeIntervalSince1970: TimeInterval($0)))
		}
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

		topSpeedValue = max(0, maxSpeed * speedFactor)
		formattedTopSpeed = String(format: "%.0f %@", topSpeedValue, speedUnit)

		speedBuckets = Self.speedBuckets(
			segments: clSegments,
			speeds: speedsBySegment,
			config: .standard(useMiles: useMiles),
			speedFactor: speedFactor,
			totalDistance: totalDistance * distanceFactor,
			duration: activity.duration
		)
	}

	// MARK: - Private

	/// "June 17, 4:12 PM" 式开始时间
	private static let startTimeFormatter: DateFormatter = {
		let formatter = DateFormatter()
		formatter.dateFormat = "MMMM d, h:mm a"
		formatter.locale = Locale(identifier: "en_US_POSIX")
		return formatter
	}()

	/// 速度档位占比：统计全部采样时长（含停车/怠速），相邻点对时长按后点速度归档
	/// （速度取中值滤波后的值，与曲线/Top Speed 同源）；
	/// 取整误差并入时长最大档保证合计 100。数据不足返回 nil
	private static func speedBuckets(
		segments: [[CLLocation]],
		speeds: [[Double]],
		config: SpeedBucketConfig,
		speedFactor: Double,
		totalDistance: Double,
		duration: TimeInterval
	) -> [SpeedBucketShare]? {
		var durations = [Double](repeating: 0, count: config.boundaries.count + 1)
		for (segmentIndex, segment) in segments.enumerated() where segment.count > 1 {
			for index in 1..<segment.count {
				let interval = segment[index].timestamp
					.timeIntervalSince(segment[index - 1].timestamp)
				guard interval > 0 else { continue }
				let speed = speeds[segmentIndex][index] * speedFactor
				let bucket = config.boundaries.firstIndex { speed < $0 }
					?? config.boundaries.count
				durations[bucket] += interval
			}
		}

		let total = durations.reduce(0, +)
		let pointCount = segments.reduce(0) { $0 + $1.count }
		guard pointCount >= 2, total > 0, totalDistance >= 0.1, duration >= 3 else {
			return nil
		}

		var percents = durations.map { Int(($0 / total * 100).rounded()) }
		let diff = 100 - percents.reduce(0, +)
		if diff != 0,
			let maxIndex = durations.indices.max(by: { durations[$0] < durations[$1] }) {
			percents[maxIndex] = max(0, percents[maxIndex] + diff)
		}
		return percents.enumerated().map {
			SpeedBucketShare(label: config.label(at: $0.offset), percent: $0.element)
		}
	}

	/// 真实车辆的加速度物理上限（m/s²）：≈1.2g。
	/// 量产车弹射极限 ~1.4g、ABS 极限制动 ~1.2g；判据要求两侧同时超限且方向相反，
	/// 误杀需要"≥1.2g 加速后紧接 ≥1.2g 制动、各只持续一个采样"——公路驾驶不存在此工况
	private static let maxPlausibleAcceleration: Double = 12

	/// 仅剔除物理上不可能的孤立速度尖刺（负值先钳 0），其余数据一律原样、不做平滑。
	/// 判据用隐含加速度（Δv ÷ 相邻点真实时间差）而非固定 Δv：采样按距离过滤、
	/// 间隔不均，时间越长允许的速度变化越大，避免误杀低速大间隔下的真实提速。
	/// - 内部点：相对前后邻点的隐含加速度同时超过 ±1.2g 且方向相反（凭空凸起/凹陷）
	///   → 判定 GPS 坏点，按时间加权插值替换；单向猛加速/急刹是连续同向变化，永不命中
	/// - 段首/尾点：与唯一邻点的隐含加速度超限即替换为邻点值
	///   （录制起点由缓存位置播种，速度可能是陈旧值，会污染 Top Speed）
	/// - dt ≤ 0 的点对无法度量，跳过不动
	private static func despikedSpeeds(_ segment: [CLLocation]) -> [Double] {
		var speeds = segment.map { max(0, $0.speed) }
		guard speeds.count > 1 else { return speeds }

		let limit = Self.maxPlausibleAcceleration
		func interval(after index: Int) -> TimeInterval {
			segment[index + 1].timestamp.timeIntervalSince(segment[index].timestamp)
		}

		// 内部点：双边加速度判据
		for index in 1..<(speeds.count - 1) {
			let dtPrev = interval(after: index - 1)
			let dtNext = interval(after: index)
			guard dtPrev > 0, dtNext > 0 else { continue }
			let accelFromPrev = (speeds[index] - speeds[index - 1]) / dtPrev
			let accelToNext = (speeds[index + 1] - speeds[index]) / dtNext
			let isSpikeUp = accelFromPrev > limit && accelToNext < -limit
			let isSpikeDown = accelFromPrev < -limit && accelToNext > limit
			if isSpikeUp || isSpikeDown {
				speeds[index] = speeds[index - 1]
					+ (speeds[index + 1] - speeds[index - 1]) * dtPrev / (dtPrev + dtNext)
			}
		}

		// 段首/尾：单边判据
		let firstInterval = interval(after: 0)
		if firstInterval > 0, abs(speeds[1] - speeds[0]) / firstInterval > limit {
			speeds[0] = speeds[1]
		}
		let lastIndex = speeds.count - 1
		let lastInterval = interval(after: lastIndex - 1)
		if lastInterval > 0, abs(speeds[lastIndex] - speeds[lastIndex - 1]) / lastInterval > limit {
			speeds[lastIndex] = speeds[lastIndex - 1]
		}

		return speeds
	}

	/// 速度曲线展示用平滑：居中滑动平均（前缀和实现）。
	/// 瞬时 GPS 速度只做坏点剔除（despikedSpeeds）不做平滑，逐点噪声在最多 500 个采样
	/// 挤进 ~340pt 绘图区时呈现为锯齿，cubicBezier 在亚像素点距下无平滑效果；
	/// 均值先于降采样也消除了隔点抽取的混叠。只影响曲线形态与按压气泡读数，
	/// Top Speed / 速度分布 / 保存数据均用未平滑值。
	/// - Note: 窗宽取降采样桶宽（每个绘图点 ≈ 桶内均值即可抗混叠），不能按总点数
	///   比例取——长途轨迹上万点时窗口会宽达 ±3km，起步/刹车/红灯全被抹平；
	///   边界处窗口对称收窄，否则 0km 处的起步低速会被后方巡航速度平均掉
	private static func smoothedForChart(_ raw: [(Double, Double)]) -> [(Double, Double)] {
		let count = raw.count
		let bucketStride = max(1, count / 500)
		let halfWindow = max(2, bucketStride)
		guard count > halfWindow * 2 else { return raw }
		var prefixSums: [Double] = [0]
		prefixSums.reserveCapacity(count + 1)
		var runningSum = 0.0
		for point in raw {
			runningSum += point.1
			prefixSums.append(runningSum)
		}
		return raw.enumerated().map { index, point in
			let edgeLimitedHalfWindow = min(halfWindow, index, count - 1 - index)
			let lower = index - edgeLimitedHalfWindow
			let upper = index + edgeLimitedHalfWindow
			let sum = prefixSums[upper + 1] - prefixSums[lower]
			return (point.0, sum / Double(upper - lower + 1))
		}
	}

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
