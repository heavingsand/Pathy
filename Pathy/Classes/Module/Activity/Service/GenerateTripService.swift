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
	/// 相邻落点之间道路折点的补点阈值（米）：折点偏离两落点连线超过该值就必须补回。
	/// 1Hz 时间采样一秒跨过十几米、会整段跨过弯道与路口的折点，只连相邻落点等于
	/// 从弯道内侧抄近路（90° 路口可差 6~9m，宽于一个车道），视觉上就是压在建筑和山体上
	private static let maxChordDeviation: CLLocationDistance = 3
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

	// MARK: - 冲刺窗口参数

	/// 冲到最高速度后的保持时长（秒），到点后回落——制造"某个时刻达到最大速度"的孤峰
	private static let spikeHoldDuration: ClosedRange<TimeInterval> = 4...10

	// MARK: - 首末连接段参数

	/// Directions 会把起终点吸附到最近的可行驶道路，几何首末点与用户所选地点存在偏移
	/// （街边地址几米、POI 是质心时可达数百米）。偏移超过该值就补连接段，
	/// 保证轨迹首末点与所选地点严格重合；不设上限——所选点离路网多远都要走到点上。
	/// 阈值只用于挡掉亚米级差异（该量级肉眼与 GPS 噪声都不可分辨，补进去只会多一个退化段）
	private static let bridgeMinGap: CLLocationDistance = 0.5
	/// 连接段（驶入 / 驶出场地）目标速度，m/s（约 14km/h）
	private static let bridgeCruiseSpeed: Double = 4

	// MARK: - Public

	/// - Parameters:
	///   - origin: 用户所选起点（非 Directions 吸附点），用于补首连接段
	///   - destination: 用户所选终点，用于补末连接段
	///   - maxSpeed: 最高速度硬上限（m/s），nil 不限速。设置时轨迹任何点不超过该值，
	///     且会在停靠点之间安排一段加速—保持—回落的冲刺使峰值恰好达到该值；
	///     其余里程仍按路线实际速度行驶
	static func makeTrip(
		route: MapboxDirectionsRes,
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D,
		departure: DepartureTime,
		maxSpeed: Double? = nil
	) -> GeneratedTrip {
		let roadCoords = roadCoordinates(of: route)
		let bridge = bridged(roadCoords: roadCoords, origin: origin, destination: destination)
		let coords = bridge.coords
		logRouteFidelity(
			route: route,
			roadCoords: roadCoords,
			origin: origin,
			destination: destination
		)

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

		let (cruiseTargets, isSynthetic) = targetSpeeds(
			route: route,
			path: path,
			bridge: bridge,
			maxSpeed: maxSpeed
		)
		let stops = plannedStops(
			route: route,
			path: path,
			coordinateIndexOffset: bridge.head == nil ? 0 : 1
		)
		// 冲刺窗口要避开停靠点的刹车包络，须在 plannedStops 之后应用
		let targets = maxSpeed.map {
			spiked(targets: cruiseTargets, path: path, stops: stops, maxSpeed: $0)
		} ?? cruiseTargets
		let samples = simulate(
			path: path,
			targets: targets,
			synthesizeTraffic: isSynthetic,
			stops: stops,
			maxSpeed: maxSpeed
		)

		let totalDuration = samples.last?.time ?? route.duration
		let startDate = resolveStartDate(departure: departure, totalDuration: totalDuration)

		// 采样落点：1Hz 样本过 10m 距离过滤（低速/停车段自然稀疏），
		// 首末点与停靠点到站样本（关键帧）必发，保证刹停过程在图表上可见；
		// 相邻落点之间被时间采样跨过的弯道折点按 maxChordDeviation 补回（不受距离过滤约束），
		// 保证绘制折线始终贴着道路，不从路口拐角与弯道内侧抄近路
		var locations: [CLLocation] = []
		var lastEmitted: (sample: Sample, location: CLLocation)?
		for (index, sample) in samples.enumerated() {
			let location = makeLocation(
				coordinate: path.coordinate(at: sample.s),
				speed: sample.v,
				timestamp: startDate.addingTimeInterval(sample.time)
			)
			let isForced = index == 0 || index == samples.count - 1 || sample.isKeyframe
			if !isForced, let last = lastEmitted,
				location.distance(from: last.location) < minimumRecordDistance {
				continue
			}
			if let last = lastEmitted {
				locations.append(contentsOf: roadVertexLocations(
					path: path,
					from: last.sample,
					to: sample,
					startDate: startDate
				))
			}
			locations.append(location)
			lastEmitted = (sample, location)
		}

		return GeneratedTrip(
			locations: locations,
			startDate: startDate,
			duration: totalDuration,
			distance: route.distance + (bridge.head ?? 0) + (bridge.tail ?? 0)
		)
	}

	/// 预览用坐标：路线几何 + 首末连接段（与生成轨迹同一口径，仅坐标无速度 / 时间戳），
	/// 保证表单页预览线与最终生成的轨迹首末点一致
	static func trackCoordinates(
		route: MapboxDirectionsRes,
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D
	) -> [CLLocationCoordinate2D] {
		bridged(
			roadCoords: roadCoordinates(of: route),
			origin: origin,
			destination: destination
		).coords
	}

	// MARK: - 路线几何

	/// GeoJSON [lon, lat] 转坐标（长度不足的异常点丢弃）
	private static func roadCoordinates(of route: MapboxDirectionsRes) -> [CLLocationCoordinate2D] {
		route.geometry.coordinates.compactMap { pair -> CLLocationCoordinate2D? in
			guard pair.count >= 2 else { return nil }
			return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
		}
	}

	/// 道路几何 + 首末连接段。head / tail 为对应连接段长度（米），nil 表示未补
	private static func bridged(
		roadCoords: [CLLocationCoordinate2D],
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D
	) -> (coords: [CLLocationCoordinate2D], head: CLLocationDistance?, tail: CLLocationDistance?) {
		guard let first = roadCoords.first, let last = roadCoords.last else {
			return (roadCoords, nil, nil)
		}
		let headGap = distance(from: origin, to: first)
		let tailGap = distance(from: last, to: destination)
		let head = headGap >= bridgeMinGap ? headGap : nil
		let tail = tailGap >= bridgeMinGap ? tailGap : nil

		var coords = roadCoords
		if head != nil {
			coords.insert(origin, at: 0)
		}
		if tail != nil {
			coords.append(destination)
		}
		return (coords, head, tail)
	}

	/// 两点间距（米）
	private static func distance(
		from: CLLocationCoordinate2D,
		to: CLLocationCoordinate2D
	) -> CLLocationDistance {
		CLLocation(latitude: from.latitude, longitude: from.longitude)
			.distance(from: CLLocation(latitude: to.latitude, longitude: to.longitude))
	}

	/// 两个落点之间被时间采样跨过的道路折点：偏离两点连线超过 maxChordDeviation 的必须补回。
	/// 时间戳与速度按弧长比例插值，与相邻样本保持连续（不产生速度尖刺）
	private static func roadVertexLocations(
		path: RoutePath,
		from previous: Sample,
		to current: Sample,
		startDate: Date
	) -> [CLLocation] {
		let span = current.s - previous.s
		guard span > 0 else { return [] }
		return path
			.deviatingVertexLengths(from: previous.s, to: current.s, tolerance: maxChordDeviation)
			.map { vertexS in
				let ratio = (vertexS - previous.s) / span
				return makeLocation(
					coordinate: path.coordinate(at: vertexS),
					speed: previous.v + (current.v - previous.v) * ratio,
					timestamp: startDate.addingTimeInterval(
						previous.time + (current.time - previous.time) * ratio
					)
				)
			}
	}

	/// 生成侧诊断（仅 DEBUG）：一行判断服务端是否给了完整分辨率的驾车路线——
	/// avgSpacing 正常 10~30m（overview 非 full 会抽稀到 60m 以上）、
	/// annotation 与几何段数不匹配同样说明几何被抽稀、impliedSpeed < 3m/s 说明不是驾车 profile；
	/// snapStart / snapEnd 为所选地点到吸附点的距离，即补出来的首末连接段长度
	private static func logRouteFidelity(
		route: MapboxDirectionsRes,
		roadCoords: [CLLocationCoordinate2D],
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D
	) {
		let snapStart = roadCoords.first.map { distance(from: origin, to: $0) } ?? 0
		let snapEnd = roadCoords.last.map { distance(from: $0, to: destination) } ?? 0
		let roadSegmentCount = max(roadCoords.count - 1, 0)
		let annotationState: String
		if let speedCount = route.annotation?.speed.count {
			annotationState = speedCount == roadSegmentCount
				? "aligned"
				: "mismatch(\(speedCount)/\(roadSegmentCount))"
		} else {
			annotationState = "missing"
		}
		let spacing = roadSegmentCount > 0 ? route.distance / Double(roadSegmentCount) : 0
		BUDLog(
			"""
			Generate trip route: distance=\(Int(route.distance))m duration=\(Int(route.duration))s \
			impliedSpeed=\(String(format: "%.1f", route.distance / max(route.duration, 1)))m/s \
			vertices=\(roadCoords.count) avgSpacing=\(String(format: "%.1f", spacing))m \
			annotation=\(annotationState) signals=\(route.trafficSignals?.count ?? 0) \
			snapStart=\(Int(snapStart))m snapEnd=\(Int(snapEnd))m
			"""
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
	/// （期间不产生样本，与真实录制静止无新点一致）。
	/// maxSpeed 为硬上限：顶格段（target == 上限）直接以上限为 desired，
	/// 其余段涨落/漂移叠加后 clamp，任何样本速度不越顶
	private static func simulate(
		path: RoutePath,
		targets: [Double],
		synthesizeTraffic: Bool,
		stops: [PlannedStop],
		maxSpeed: Double?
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
		// 硬上限：首末/到站随机残速与巡航 desired 都不得超过
		let speedCap = maxSpeed ?? .infinity

		var v = min(Double.random(in: boundarySpeedRange), speedCap)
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
				v = min(Double.random(in: boundarySpeedRange), speedCap)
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
			// 顶格段（冲刺窗口 / 被 clamp 到上限的快段）：地板油不叠涨落漂移，
			// v 稳贴上限，峰值必现且任何点不越顶
			let isFloored = target >= speedCap
			if synthesizeTraffic, !isFloored {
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

			// 目标巡航速度 + 平滑涨落（小步随机游走，步长按 dt 缩放，夹在 ±cruiseNoiseRatio 内）；
			// 顶格段不使用 noise，但状态照常演进，离开顶格段后曲线平滑
			let noiseStep = Double.random(in: -cruiseNoiseStepRatio...cruiseNoiseStepRatio) * target * dt
			noise = min(max(noise + noiseStep, -cruiseNoiseRatio * target), cruiseNoiseRatio * target)
			var desired = isFloored
				? speedCap
				: min(max(target + noise, minimumCruiseSpeed * 0.5), speedCap)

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
				v: min(Double.random(in: boundarySpeedRange), speedCap),
				isKeyframe: true
			))
		}
		return samples
	}

	/// 每段（coords[i] → [i+1]）的目标巡航速度，长度恒等于 path.segmentCount：
	/// 道路段取 annotation.speed（已含实时路况快慢），缺失或长度不匹配时退化为全程基准速度
	/// （isSynthetic = true，模拟侧自行合成车流起伏）；首末连接段取 bridgeCruiseSpeed。
	/// maxSpeed 设置时道路段过 limited(roadTargets:maxSpeed:) 逐段 clamp，连接段同受上限约束
	private static func targetSpeeds(
		route: MapboxDirectionsRes,
		path: RoutePath,
		bridge: (coords: [CLLocationCoordinate2D], head: CLLocationDistance?, tail: CLLocationDistance?),
		maxSpeed: Double?
	) -> (values: [Double], isSynthetic: Bool) {
		let headCount = bridge.head == nil ? 0 : 1
		let tailCount = bridge.tail == nil ? 0 : 1
		let roadSegmentCount = max(path.segmentCount - headCount - tailCount, 0)
		let baseSpeed = max(route.distance / max(route.duration, 1), minimumCruiseSpeed)

		var values: [Double]
		var isSynthetic: Bool
		if let annotation = route.annotation, annotation.speed.count == roadSegmentCount {
			// 非有限值会顺着 v 传染到弧长 s，令模拟循环首轮即退出（整条轨迹退化为首末两点直线），
			// 单段异常降级为全程基准速度
			values = annotation.speed.map { $0.isFinite ? max($0, minimumCruiseSpeed) : baseSpeed }
			isSynthetic = false
		} else {
			values = Array(repeating: baseSpeed, count: roadSegmentCount)
			isSynthetic = true
		}
		if let maxSpeed {
			values = limited(roadTargets: values, maxSpeed: maxSpeed)
		}
		// 驶入/驶出场地本来就是低速爬行，不参与放大，只受上限约束
		let bridgeSpeed = min(bridgeCruiseSpeed, maxSpeed ?? .infinity)
		values.insert(contentsOf: Array(repeating: bridgeSpeed, count: headCount), at: 0)
		values.append(contentsOf: Array(repeating: bridgeSpeed, count: tailCount))
		return (values, isSynthetic)
	}

	/// 应用最高速度到道路段目标速度：逐段 clamp（原本快的路段贴顶巡航，峰值自然出现）。
	/// 全程都低于上限时峰值由 spiked(targets:path:stops:maxSpeed:) 的冲刺窗口保证
	private static func limited(roadTargets: [Double], maxSpeed: Double) -> [Double] {
		let cap = max(maxSpeed, minimumCruiseSpeed)
		return roadTargets.map { min($0, cap) }
	}

	/// 需要时插入一段"地板油"冲刺窗口，保证峰值速度恰好达到上限：
	/// clamp 后已有段贴顶（路线本身比上限快）则原样返回；
	/// 否则在停靠点之间选一段抬升目标速度——加速、保持数秒、回落，
	/// 其余里程仍按路线实际速度行驶
	private static func spiked(
		targets: [Double],
		path: RoutePath,
		stops: [PlannedStop],
		maxSpeed: Double
	) -> [Double] {
		let cap = max(maxSpeed, minimumCruiseSpeed)
		guard let maxTarget = targets.max(), maxTarget < cap else { return targets }

		// 冲刺窗口 = 加速段 + 保持段：目标速度只在窗口内为上限，窗口外仍是巡航目标，
		// 车不会提前提速——所以爬到上限所需的加速里程必须整个包在窗口里
		// （按最保守加速度、从 0 起算，simulate 随机抽到任何值都够距离爬到顶）；
		// 回落不占窗口（离开窗口目标回落，v 按减速度自然衰减），
		// 但窗口尾部必须离下一停靠点足够远，否则刹车包络会把峰值削掉
		let accelDistance = cap * cap / (2 * accelerationRange.lowerBound)
		let brakeDistance = cap * cap / (2 * decelerationRange.lowerBound)
		let holdDistance = cap * Double.random(in: spikeHoldDuration)
		let windowLength = accelDistance + holdDistance

		// 起点与各停靠点（含终点，弧长升序）切出自由区间，去尾（刹车包络）得候选 zone
		var zones: [(start: Double, end: Double)] = []
		var intervalStart: Double = 0
		for stop in stops {
			let zoneEnd = stop.s - brakeDistance
			if zoneEnd > intervalStart {
				zones.append((intervalStart, zoneEnd))
			}
			intervalStart = stop.s
		}

		// 段中点是否落在 zone 内的判据统一用几何段中点
		func segmentMid(_ index: Int) -> Double {
			(path.cumulative[index] + path.cumulative[index + 1]) / 2
		}

		let fitting = zones.filter { $0.end - $0.start >= windowLength }
		var window: ClosedRange<Double>?
		if !fitting.isEmpty {
			// 选原目标速度最快的段所在的 zone，把保持段（窗口末端）压在该段附近
			// （高速路段冲刺最自然），再整体 clamp 进 zone
			var bestScore = -Double.infinity
			var bestCenter = fitting[0].start
			var bestZone = fitting[0]
			for zone in fitting {
				for index in 0..<path.segmentCount {
					let mid = segmentMid(index)
					guard mid >= zone.start, mid <= zone.end, targets[index] > bestScore else { continue }
					bestScore = targets[index]
					bestCenter = mid
					bestZone = zone
				}
			}
			let end = min(max(bestCenter + holdDistance / 2, bestZone.start + windowLength), bestZone.end)
			window = (end - windowLength)...end
		} else if let widest = zones.max(by: { ($0.end - $0.start) < ($1.end - $1.start) }) {
			// 放不下完整窗口：整个最长 zone 做窗口，峰值尽力而为
			window = widest.start...widest.end
			BUDLog(
				"Top speed spike degraded: zone \(Int(widest.end - widest.start))m < window \(Int(windowLength))m"
			)
		} else {
			BUDLog("Top speed spike skipped: no stop-free zone fits acceleration to \(cap) m/s")
		}
		guard let window else { return targets }

		var result = targets
		for index in 0..<path.segmentCount where window.contains(segmentMid(index)) {
			result[index] = cap
		}
		return result
	}

	/// 随机挑选部分信号灯作为途中停靠点（带最小间距与首末端豁免），终点固定刹停
	/// - Parameter coordinateIndexOffset: 补首连接段后几何下标整体后移的量
	private static func plannedStops(
		route: MapboxDirectionsRes,
		path: RoutePath,
		coordinateIndexOffset: Int
	) -> [PlannedStop] {
		var stops: [PlannedStop] = []
		var lastStopS = -signalMinSpacing
		let signals = (route.trafficSignals ?? []).sorted { $0.geometryIndex < $1.geometryIndex }
		for signal in signals {
			let index = signal.geometryIndex + coordinateIndexOffset
			guard signal.geometryIndex > 0, index < path.segmentCount else { continue }
			let s = path.length(atCoordinateIndex: index)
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

		/// 弧长区间 (fromS, toS) 内、偏离两端连线超过 tolerance 的折点弧长（升序）。
		/// 时间采样跨过的弯道折点由此补回，绘制折线与道路的最大偏差不超过 tolerance
		func deviatingVertexLengths(
			from fromS: Double,
			to toS: Double,
			tolerance: CLLocationDistance
		) -> [Double] {
			// 区间本身短于 tolerance 时，任何折点的垂距都不可能超过 tolerance（上界为区间长的一半）
			guard toS - fromS > tolerance else { return [] }
			let lower = firstVertexIndex(beyond: fromS)
			let upper = firstVertexIndex(beyond: toS)
			guard lower < upper else { return [] }
			var result: [Double] = []
			appendDeviatingVertices(
				in: lower..<upper,
				from: coordinate(at: fromS),
				to: coordinate(at: toS),
				tolerance: tolerance,
				into: &result
			)
			return result
		}

		/// 第一个弧长 > s 的折点下标（cumulative 单调不减，二分）
		private func firstVertexIndex(beyond s: Double) -> Int {
			var low = 0
			var high = cumulative.count
			while low < high {
				let mid = (low + high) / 2
				if cumulative[mid] > s { high = mid } else { low = mid + 1 }
			}
			return low
		}

		/// Douglas–Peucker 取舍：区间内垂距最远的折点超过 tolerance 就保留，
		/// 再对其两侧子区间递归判定（中序遍历，结果天然按弧长升序）
		private func appendDeviatingVertices(
			in indices: Range<Int>,
			from start: CLLocationCoordinate2D,
			to end: CLLocationCoordinate2D,
			tolerance: CLLocationDistance,
			into result: inout [Double]
		) {
			guard !indices.isEmpty else { return }
			var farthest = indices.lowerBound
			var maxDeviation = -1.0
			for index in indices {
				let deviation = Self.deviation(of: coords[index], fromChord: start, to: end)
				if deviation > maxDeviation {
					maxDeviation = deviation
					farthest = index
				}
			}
			guard maxDeviation > tolerance else { return }
			let apex = coords[farthest]
			appendDeviatingVertices(
				in: indices.lowerBound..<farthest,
				from: start,
				to: apex,
				tolerance: tolerance,
				into: &result
			)
			result.append(cumulative[farthest])
			appendDeviatingVertices(
				in: (farthest + 1)..<indices.upperBound,
				from: apex,
				to: end,
				tolerance: tolerance,
				into: &result
			)
		}

		/// 折点到弦（start → end）的垂距，米。局部等距投影，弦长在百米级时误差可忽略
		private static func deviation(
			of point: CLLocationCoordinate2D,
			fromChord start: CLLocationCoordinate2D,
			to end: CLLocationCoordinate2D
		) -> CLLocationDistance {
			let metersPerDegree = 111_320.0
			let longitudeScale = cos(start.latitude * .pi / 180)
			func project(_ coordinate: CLLocationCoordinate2D) -> (x: Double, y: Double) {
				(
					(coordinate.longitude - start.longitude) * metersPerDegree * longitudeScale,
					(coordinate.latitude - start.latitude) * metersPerDegree
				)
			}
			let target = project(point)
			let chord = project(end)
			let chordLengthSquared = chord.x * chord.x + chord.y * chord.y
			guard chordLengthSquared > 0 else {
				return (target.x * target.x + target.y * target.y).squareRoot()
			}
			// 垂足参数夹在 [0, 1]：落在弦外的折点按到近端端点的距离计
			let ratio = min(max((target.x * chord.x + target.y * chord.y) / chordLengthSquared, 0), 1)
			let dx = target.x - chord.x * ratio
			let dy = target.y - chord.y * ratio
			return (dx * dx + dy * dy).squareRoot()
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
