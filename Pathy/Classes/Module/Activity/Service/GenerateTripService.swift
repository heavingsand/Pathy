//
//  GenerateTripService.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import Foundation
import CoreLocation

/// 模拟行程轨迹生成：以 Mapbox 分段速度为目标巡航速度做纵向动力学模拟——
/// 起步加速、信号灯/终点刹车曲线、巡航期平滑涨落，
/// 产出与真实驾驶形态一致（加速 + 匀速 + 减速）的轨迹点
enum GenerateTripService {

	struct GeneratedTrip {
		/// 单段轨迹点（altitude 为 0，海拔由调用方另行填充）
		let locations: [CLLocation]
		let startDate: Date
		/// 总时长（巡航 + 加减速损耗 + 模拟停车），秒
		let duration: Double
		/// 路径总长度，米
		let distance: Double
	}

	// MARK: - 口径常量（与真实录制一致）

	/// driving 距离过滤：与上一保留点相距 >= 10m 才入轨
	private static let minimumRecordDistance: CLLocationDistance = 10
	/// GPS 1Hz：轨迹点的采样网格
	private static let sampleInterval: TimeInterval = 1
	/// 动力学内部积分步长。必须远小于采样间隔：显式欧拉在刹车包络上的
	/// 过冲量与步长成正比，1s 步长会带着整秒的速度冲进停靠点（到站残速 5~7 m/s）
	private static let integrationStep: TimeInterval = 0.25
	/// TrackPoint 的 speed 必须为有限正数（create 校验 > 0，等于 0 会被丢点），存储下限
	private static let minimumSpeed: Double = 0.1
	/// 起步初速 / 到站与终点刹停残速的随机区间（m/s，0 ~ 约 6 km/h）：
	/// 真实 GPS 首末点带随机低速残值，恒为同一个值反而假
	private static let boundarySpeedRange = 0.0...1.7

	// MARK: - 动力学参数

	/// 舒适加速度区间，每次生成随机取值（不同 trip 驾驶风格略有差异），m/s²。
	/// 上限须远小于详情页去尖刺阈值 12 m/s²，生成点永远不会被判为坏点
	private static let accelerationRange = 1.0...1.6
	/// 舒适制动减速度区间，m/s²
	private static let decelerationRange = 1.4...2.2
	/// 巡航速度平滑涨落幅度（相对目标巡航速度 ±12%）
	private static let cruiseNoiseRatio = 0.12
	/// 每秒涨落漂移步长（相对目标速度），小步随机游走保证曲线平滑
	private static let cruiseNoiseStepRatio = 0.05
	/// 目标巡航速度下限（保证持续前进、模拟必然收敛），m/s
	private static let minimumCruiseSpeed = 0.8
	/// annotation 缺失（后端旧契约、只有全程基准速度）时，目标速度叠加 ±40% 慢漂移
	/// 合成 stop-and-go 车流——否则匀速目标在图表上是一条死平的直线
	private static let fallbackWanderAmplitude = 0.4
	/// 慢漂移每秒相对步长（随机游走 + 边界反射，周期约几十秒）
	private static let fallbackWanderStepRatio = 0.08
	/// 慢漂移均值回归系数（1/s）：持续把漂移拉回 0，
	/// 抑制单程平均速度整体走高/走低导致的总时长偏差
	private static let fallbackWanderReversion = 0.04
	/// 漂移压低调和平均速度、拉长总时长，轻微上调均值补偿
	private static let fallbackWanderCompensation = 1.06
	/// 1s 网格上 |Δv| ≥ 该比例 × min(加/减速度) 判为加减速段，
	/// 样本升级为关键帧强制入轨——起步/刹车的渐变序列不被 10m 距离过滤吞掉
	private static let rampKeyframeDeltaRatio = 0.5

	// MARK: - 信号灯停车参数

	/// 随机在约四成信号灯处停车
	private static let signalStopProbability = 0.4
	/// 每次停 10~40s（模拟值，Mapbox 不提供单灯实时相位）
	private static let signalStopDuration: ClosedRange<TimeInterval> = 10...40
	/// 相邻停车点最小间距，避免复杂路口连续趴窝
	private static let signalMinSpacing: CLLocationDistance = 50
	/// 距起点/终点太近的信号灯不停（起步要提速，终点本身要刹停）
	private static let signalEndClearance: CLLocationDistance = 30

	// MARK: - Public

	static func makeTrip(route: MapboxDirectionsRes, departure: DepartureTime) -> GeneratedTrip {
		let coords = route.geometry.coordinates.compactMap { pair -> CLLocationCoordinate2D? in
			guard pair.count >= 2 else { return nil }
			return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
		}

		let path = RoutePath(coords: coords)
		guard coords.count >= 2, path.totalLength > 0 else {
			// 防御：路径异常时退化为单点（create 侧有单点兜底逻辑）
			let startDate = resolveStartDate(departure: departure, totalDuration: route.duration)
			let single = coords.first.map {
				makeLocation(coordinate: $0, speed: minimumSpeed, timestamp: startDate)
			}
			return GeneratedTrip(
				locations: single.map { [$0] } ?? [],
				startDate: startDate,
				duration: route.duration,
				distance: route.distance
			)
		}

		let (targets, isSynthetic) = targetSpeeds(route: route, path: path)
		let stops = plannedStops(route: route, path: path)
		let samples = simulate(
			path: path,
			targets: targets,
			synthesizeTraffic: isSynthetic,
			stops: stops
		)

		let totalDuration = samples.last?.time ?? route.duration
		let startDate = resolveStartDate(departure: departure, totalDuration: totalDuration)

		// 采样落点：1Hz 样本过 10m 距离过滤（低速/停车段自然稀疏），
		// 首末点与停靠点到站样本（关键帧）必发，保证刹停过程在图表上可见
		var locations: [CLLocation] = []
		var lastEmitted: CLLocation?
		for (index, sample) in samples.enumerated() {
			let location = makeLocation(
				coordinate: path.coordinate(at: sample.s),
				speed: sample.v,
				timestamp: startDate.addingTimeInterval(sample.time)
			)
			let isForced = index == 0 || index == samples.count - 1 || sample.isKeyframe
			if !isForced, let last = lastEmitted,
				location.distance(from: last) < minimumRecordDistance {
				continue
			}
			locations.append(location)
			lastEmitted = location
		}

		return GeneratedTrip(
			locations: locations,
			startDate: startDate,
			duration: totalDuration,
			distance: route.distance
		)
	}

	// MARK: - 动力学模拟

	/// 时间轴上的一次采样：t 时刻位于弧长 s 处、瞬时速度 v；
	/// isKeyframe（停靠点到站）不受距离过滤，保证刹停低速点入轨
	private struct Sample {
		let time: TimeInterval
		let s: Double
		let v: Double
		var isKeyframe = false
	}

	/// 途中停靠点：位于弧长 s 处刹停并停留 dwell 秒（终点 dwell 为 0）
	private struct PlannedStop {
		let s: Double
		let dwell: TimeInterval
	}

	/// 纵向动力学模拟：0.25s 细步长积分、1s 网格出样。
	/// 速度受三重约束——目标巡航速度（含平滑涨落）、加/减速度限幅、
	/// 距前方停靠点的刹车包络 v <= sqrt(2·a·d)；停靠点处消耗停留时长
	/// （期间不产生样本，与真实录制静止无新点一致）
	private static func simulate(
		path: RoutePath,
		targets: [Double],
		synthesizeTraffic: Bool,
		stops: [PlannedStop]
	) -> [Sample] {
		let acceleration = Double.random(in: accelerationRange)
		let deceleration = Double.random(in: decelerationRange)
		let total = path.totalLength
		let dt = integrationStep
		let substepsPerSample = Int((sampleInterval / dt).rounded())
		// 网格 |Δv| 超过该值判为加减速段（起步/刹车/段间变速），样本强制入轨
		let rampDeltaV = rampKeyframeDeltaRatio * min(acceleration, deceleration) * sampleInterval

		// 上界：全程按最低巡航速度爬完 + 全部停留 + 余量，防数值意外死循环
		let timeCap = total / minimumCruiseSpeed + stops.reduce(0) { $0 + $1.dwell } + 600

		var v = Double.random(in: boundarySpeedRange)
		var samples: [Sample] = [Sample(time: 0, s: 0, v: v)]
		var time: TimeInterval = 0
		var s: Double = 0
		var noise: Double = 0
		var wander: Double = 0
		var lastGridV: Double = 0
		var stopIndex = 0
		var substep = 0

		while s < total - 0.25, time < timeCap {
			// 进入停靠窗口：先补到站关键帧（贴站刹停，保证刹停低速点必上轨迹），
			// 再吃掉停留时长后从静止起步。到站统一走此分支，
			// 无论上一步是精确贴站还是缓爬进窗口
			if stopIndex < stops.count, s >= stops[stopIndex].s - 0.5 {
				let stop = stops[stopIndex]
				stopIndex += 1
				// 到站时间 = 把窗口残速按减速度刹完的时间（保持物理减速率，不出现瞬时急刹）；
				// 到站残速随机取低值（缓行压线），不恒为下限
				time += max(v / deceleration, dt)
				s = stop.s
				v = Double.random(in: boundarySpeedRange)
				noise = 0
				lastGridV = v
				samples.append(Sample(time: time, s: s, v: v, isKeyframe: true))
				if stop.dwell > 0 {
					time += stop.dwell
				}
				continue
			}

			time += dt
			substep += 1

			var target = max(targets[path.segmentIndex(at: s)], minimumCruiseSpeed)
			if synthesizeTraffic {
				// annotation 缺失：目标速度叠加慢漂移（均值回归随机游走 + 边界反射），
				// 合成 stop-and-go 车流起伏，否则匀速目标全程一条死平直线
				wander -= fallbackWanderReversion * wander * dt
				wander += Double.random(in: -fallbackWanderStepRatio...fallbackWanderStepRatio) * dt
				if wander > fallbackWanderAmplitude {
					wander = 2 * fallbackWanderAmplitude - wander
				}
				if wander < -fallbackWanderAmplitude {
					wander = -2 * fallbackWanderAmplitude - wander
				}
				target = max(target * fallbackWanderCompensation * (1 + wander), minimumCruiseSpeed)
			}

			// 目标巡航速度 + 平滑涨落（小步随机游走，步长按 dt 缩放，夹在 ±cruiseNoiseRatio 内）
			let noiseStep = Double.random(in: -cruiseNoiseStepRatio...cruiseNoiseStepRatio) * target * dt
			noise = min(max(noise + noiseStep, -cruiseNoiseRatio * target), cruiseNoiseRatio * target)
			var desired = max(target + noise, minimumCruiseSpeed * 0.5)

			// 刹车包络：逼近停靠点（含终点）时速度不得超过可刹停曲线
			let distanceToStop = stopIndex < stops.count ? max(stops[stopIndex].s - s, 0) : .infinity
			desired = min(desired, (2 * deceleration * distanceToStop).squareRoot())

			// 加/减速度限幅
			v = min(max(desired, v - deceleration * dt), v + acceleration * dt)
			v = max(v, 0)

			// 推进（不越过停靠点，到站由循环顶部统一处理）
			s += v * dt
			if stopIndex < stops.count {
				s = min(s, stops[stopIndex].s)
			}
			if substep % substepsPerSample == 0 {
				// 加减速段的网格样本升级为关键帧：起步/刹车的渐变点序列
				// 间距不足 10m，不强发会被距离过滤吞掉，图表上只剩速度跳变
				let isRamping = abs(v - lastGridV) >= rampDeltaV
				lastGridV = v
				samples.append(Sample(time: time, s: s, v: v, isKeyframe: isRamping))
			}
		}

		// 终点补齐：循环在退出窗口（total - 0.25）提前结束、终点关键帧未生成时，
		// 补一个贴站刹停关键帧（v = 0），保证终点必有减速落点
		if let last = samples.last, !(last.isKeyframe && last.s >= total - 0.5) {
			let residual = max(total - last.s, 0)
			let tailTime = max(residual / max(last.v, minimumSpeed), last.v / deceleration, dt)
			samples.append(Sample(
				time: last.time + tailTime,
				s: total,
				v: Double.random(in: boundarySpeedRange),
				isKeyframe: true
			))
		}
		return samples
	}

	/// 每段（coordinates[i] → [i+1]）的目标巡航速度：
	/// annotation.speed（已含实时路况快慢）；缺失或长度不匹配时退化为全程基准速度，
	/// isSynthetic = true 时模拟侧需自行合成车流起伏
	private static func targetSpeeds(
		route: MapboxDirectionsRes,
		path: RoutePath
	) -> (values: [Double], isSynthetic: Bool) {
		let segmentCount = path.segmentCount
		if let annotation = route.annotation, annotation.speed.count == segmentCount {
			return (annotation.speed.map { max($0, minimumCruiseSpeed) }, false)
		}
		let baseSpeed = max(route.distance / max(route.duration, 1), minimumCruiseSpeed)
		return (Array(repeating: baseSpeed, count: segmentCount), true)
	}

	/// 随机挑选部分信号灯作为途中停靠点（带最小间距与首末端豁免），终点固定刹停
	private static func plannedStops(route: MapboxDirectionsRes, path: RoutePath) -> [PlannedStop] {
		var stops: [PlannedStop] = []
		var lastStopS = -signalMinSpacing
		let signals = (route.trafficSignals ?? []).sorted { $0.geometryIndex < $1.geometryIndex }
		for signal in signals {
			guard signal.geometryIndex > 0, signal.geometryIndex < path.segmentCount else { continue }
			let s = path.length(atCoordinateIndex: signal.geometryIndex)
			guard
				s >= signalEndClearance,
				s <= path.totalLength - signalEndClearance,
				s - lastStopS >= signalMinSpacing,
				Double.random(in: 0..<1) < signalStopProbability
			else { continue }
			stops.append(PlannedStop(s: s, dwell: .random(in: signalStopDuration)))
			lastStopS = s
		}
		stops.append(PlannedStop(s: path.totalLength, dwell: 0))
		return stops
	}

	// MARK: - 路径几何

	/// 弧长参数化的路线：s（米）↔ 坐标/段下标 互查
	private struct RoutePath {
		let coords: [CLLocationCoordinate2D]
		/// cumulative[i] = 起点到 coords[i] 的弧长
		let cumulative: [Double]

		var totalLength: Double { cumulative.last ?? 0 }
		var segmentCount: Int { max(coords.count - 1, 0) }

		init(coords: [CLLocationCoordinate2D]) {
			self.coords = coords
			var cumulative: [Double] = coords.isEmpty ? [] : [0]
			for index in 1..<max(coords.count, 1) {
				let step = CLLocation(latitude: coords[index - 1].latitude, longitude: coords[index - 1].longitude)
					.distance(from: CLLocation(latitude: coords[index].latitude, longitude: coords[index].longitude))
				cumulative.append(cumulative[index - 1] + step)
			}
			self.cumulative = cumulative
		}

		func length(atCoordinateIndex index: Int) -> Double {
			cumulative[index]
		}

		/// s 所在的几何段下标（与 annotation 数组对齐），二分查找
		func segmentIndex(at s: Double) -> Int {
			var low = 0
			var high = cumulative.count - 1
			while low < high {
				let mid = (low + high + 1) / 2
				if cumulative[mid] <= s { low = mid } else { high = mid - 1 }
			}
			return min(low, segmentCount - 1)
		}

		/// 弧长 s 处的坐标（段内线性插值）
		func coordinate(at s: Double) -> CLLocationCoordinate2D {
			guard s > 0 else { return coords[0] }
			guard s < totalLength else { return coords[coords.count - 1] }
			let index = segmentIndex(at: s)
			let segmentLength = cumulative[index + 1] - cumulative[index]
			let ratio = segmentLength <= 0 ? 1 : (s - cumulative[index]) / segmentLength
			return CLLocationCoordinate2D(
				latitude: coords[index].latitude
					+ (coords[index + 1].latitude - coords[index].latitude) * ratio,
				longitude: coords[index].longitude
					+ (coords[index + 1].longitude - coords[index].longitude) * ratio
			)
		}
	}

	// MARK: - Private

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

	/// 完整 designated init：精度字段给小值、speed 有下限，
	/// 保证不被 create 的速度修补逻辑丢点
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
