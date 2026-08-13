//
//  ActivityService.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import BUDNetworking
import CoreLocation
import Defaults
import Foundation
import UIKit

/// 一条已完成活动的轨迹（供 Map 热力按 id 增量更新）：活动 id + 暂停切分的分段点。
/// 只保留坐标而非 `CLLocation`：热力渲染与取景都只用得到经纬度，
/// 而每个采样点一个 CLLocation 对象在点数上万时的分配开销与内存占用都很可观
struct CompletedTrackTrip: Sendable {
	let activityId: String
	let segments: [[CLLocationCoordinate2D]]
}

enum ActivityService {

	/// 创建一条活动记录：先上传轨迹图（失败直接抛错，不提交创建请求），
	/// 再提交创建请求；成功后广播 .activityRecordsDidChange（携带新记录）供 Home 增量更新缓存。
	/// - Parameters:
	///   - startDate: 开始录制的时刻（v2 起 startTime 必填）；异常缺失时按 endDate - duration 回推兜底
	///   - endDate: 用户结束记录的时刻
	static func create(
		title: String,
		notes: String,
		startDate: Date?,
		endDate: Date,
		duration: Double,
		distance: Double,
		trackImage: UIImage?,
		trackSegments: [[CLLocation]]
	) async throws -> Activity {
		let trackDataJSON: String
		do {
			trackDataJSON = try encodeTrackDataJSON(trackSegments)
		} catch {
			BUDLog("Failed to encode track data: \(error)")
			throw error
		}

		var trackImageURL = ""
		if let trackImage, let data = trackImage.jpegData(compressionQuality: 0.8) {
			do {
				trackImageURL = try await AWSService.shared.upload(
					data: data,
					type: .image("jpg")
				)
			} catch {
				BUDLog("Failed to upload track image: \(error)")
				throw error
			}
		}
		// 起终点坐标 [经度, 纬度]（Mapbox 顺序），供服务端反查地名；
		// 清洗已过滤非法经纬度，两端须同时存在才随请求上传
		let sanitized = sanitizedTrackSegments(trackSegments.map { $0.map(\.coordinate) })
		var startCoordinate: [Double]?
		var endCoordinate: [Double]?
		if let start = sanitized.first?.first, let end = sanitized.last?.last {
			startCoordinate = [start.longitude, start.latitude]
			endCoordinate = [end.longitude, end.latitude]
		}
		// v2 必填 startTime/endTime；startDate 异常缺失时按结束时刻回推兜底，
		// 并钳制 endTime >= startTime 满足服务端校验
		let startTime = Int((startDate ?? endDate.addingTimeInterval(-duration)).timeIntervalSince1970)
		let endTime = max(startTime, Int(endDate.timeIntervalSince1970))
		let req = ActivityCreateReq(
			title: title,
			notes: notes,
			startTime: startTime,
			endTime: endTime,
			duration: duration,
			distance: distance,
			trackImageURL: trackImageURL,
			trackDataJSON: trackDataJSON,
			startCoordinate: startCoordinate,
			endCoordinate: endCoordinate
		)
		let activity: Activity = try await ActivityAPI.create(req).perform()

		// 本地已持有完整轨迹，顺手写入详情缓存：Map 收到 .created 后可零网络取到几何，
		// 刚录完的行程进详情页也不必再请求一次
		let detail = ActivityDetail(
			activityId: activity.activityId,
			title: title,
			notes: notes,
			startTime: activity.startTime ?? req.startTime,
			duration: duration,
			distance: distance,
			trackImageURL: trackImageURL,
			trackDataJSON: trackDataJSON
		)
		await FileCache.default.save(
			data: detail,
			for: FileCacheKey.activityDetail(activityId: activity.activityId)
		)

		// 服务端响应的 activityDate 是 UTC 日 0 点，与 Home/Trends/Heatmap 的本地日 key
		// 语义不符，一律由客户端从 startTime 自算本地日
		let activityDate = Date(
			timeIntervalSince1970: TimeInterval(activity.startTime ?? req.startTime)
		).activityDayUnixSeconds
		NotificationCenter.default.post(
			name: .activityRecordsDidChange,
			object: nil,
			userInfo: [
				ActivityChange.userInfoKey: ActivityChange.created(activity, activityDate: activityDate)
			]
		)
		return activity
	}

	/// 删除一条活动记录；成功后广播 .activityRecordsDidChange（携带 activityId 与所在日）
	/// 供 Home / Trends 增量更新缓存
	/// - Parameter activityDate: 该记录所在日 0 点 unix 秒；调用方无法确定时传 nil（消费方走全量兜底）
	static func delete(activityId: String, activityDate: Int?) async throws {
		try await ActivityAPI.delete(activityId: activityId).perform()
		// 详情缓存是永久有效的，删除后必须一并清掉，避免留下已删记录的残影
		await FileCache.default.delete(for: FileCacheKey.activityDetail(activityId: activityId))
		NotificationCenter.default.post(
			name: .activityRecordsDidChange,
			object: nil,
			userInfo: [
				ActivityChange.userInfoKey: ActivityChange.deleted(
					activityId: activityId,
					activityDate: activityDate
				)
			]
		)
	}

	/// 按 activityId 拉取单条活动详情（含完整轨迹 trackDataJSON），仅能读取自己的活动；
	/// 缓存优先：命中直接返回（详情内容不可变，无需回源）；未命中才请求网络并写入缓存
	static func fetchActivity(activityId: String) async throws -> ActivityDetail {
		let cacheKey = FileCacheKey.activityDetail(activityId: activityId)
		if let cached: ActivityDetail = try? await FileCache.default.load(for: cacheKey) {
			return cached
		}
		let detail: ActivityDetail = try await ActivityAPI.detail(activityId: activityId)
			.perform()
		await FileCache.default.save(data: detail, for: cacheKey)
		return detail
	}

	/// 按 activityId 拉取单条活动轨迹（trackDataJSON 原样透传，未上传时为空串）；
	/// 缓存优先：命中直接返回（轨迹内容不可变，无需回源）；未命中才请求网络并写入缓存
	static func fetchActivityTrack(activityId: String) async throws -> ActivityTrackRes {
		let cacheKey = FileCacheKey.activityTrack(activityId: activityId)
		if let cached: ActivityTrackRes = try? await FileCache.default.load(for: cacheKey) {
			return cached
		}
		let track: ActivityTrackRes = try await ActivityAPI.track(activityId: activityId)
			.perform()
		await FileCache.default.save(data: track, for: cacheKey)
		return track
	}

	/// 按天拉取活动列表：成功写入 FileCache；网络失败降级读缓存，缓存也没有才抛错
	static func fetchList(for date: Date) async throws -> [Activity] {
		let day = date.activityDayUnixSeconds
		do {
			let res: ActivityListRes = try await ActivityAPI.list(activityDate: day)
				.perform()
			let activities = res.activities ?? []
			await FileCache.default.save(
				data: activities,
				for: FileCacheKey.activityList(timestamp: day)
			)
			return activities
		} catch let error as DecodingError {
			// 服务端对无记录的天可能返回 data 为 null 导致信封解码失败；
			// 解码错误是确定性的（重试同样失败，FileCache 也不会有），降级为空列表，
			// 否则页面会卡在"列表和空状态都不显示"的空白态
			BUDLog("Failed to decode activity list: \(error)")
			return []
		} catch {
			return try await FileCache.default.load(
				for: FileCacheKey.activityList(timestamp: day)
			)
		}
	}

	/// 按日期范围拉取活动趋势（闭区间，两端传对应日内任意时刻的 unix 秒即可，
	/// 服务端结合 timeZone 请求头归一化为日历日）：
	/// 成功写入 FileCache；网络失败降级读缓存，缓存也没有才抛错
	static func fetchTrends(startDate: Int, endDate: Int) async throws -> [TrendActivity] {
		do {
			let res: ActivityTrendsRes = try await ActivityAPI.trends(
				startDate: startDate,
				endDate: endDate
			).perform()
			let activities = res.activities ?? []
			await FileCache.default.save(
				data: activities,
				for: FileCacheKey.activityTrends(startDate: startDate, endDate: endDate)
			)
			return activities
		} catch let error as DecodingError {
			// 与 fetchList 相同：无记录时服务端可能返回 data 为 null，解码错误是确定性的，降级为空数组
			BUDLog("Failed to decode activity trends: \(error)")
			return []
		} catch {
			return try await FileCache.default.load(
				for: FileCacheKey.activityTrends(startDate: startDate, endDate: endDate)
			)
		}
	}

	/// 拉取指定日期范围内数据充足的活动轨迹（服务端已按 trip 开始时间归属范围，
	/// 并按口径过滤：≥2 点、≥0.1m、≥3s），按开始时间倒序返回（[0] 最近），
	/// 按 trip 分组（携带 activityId + 分段点）。供 Map 页个人热力使用。
	/// 不做文件缓存——跨设备增删后旧快照会对不上，Map 端只用会话级内存缓存
	/// - Parameters:
	///   - startDate: 起始日内任意时刻的 unix 秒（服务端按 timeZone 头归一化为日历日）；nil 表示不限起始
	///   - endDate: 结束日内任意时刻的 unix 秒；nil 表示不限结束
	static func fetchCompletedTracks(
		startDate: Int?,
		endDate: Int?
	) async throws -> [CompletedTrackTrip] {
		#if DEBUG
		// DEBUG：设置页「Mock 热力轨迹」开启时，返回 100 条 mock 轨迹验证热力叠加效果
		// （mock 数据不做范围过滤，各档位返回相同内容）
		if Defaults[.debugMockHeatmapTracks] {
			return generateMockHeatmapTracks()
		}
		#endif
		let tracks = try await loadActivityTracks(startDate: startDate, endDate: endDate)
		return try await decodeTrips(from: tracks)
	}

	/// 解码整包轨迹 JSON + 清洗坐标。纯 CPU 活，数据量大时是几十 MB 的解析：
	/// 放到主线程外并按 track 并发解码，调用方（HeatmapViewModel）是 @MainActor，
	/// 不显式 detached 就会压在主线程上。
	/// detached 不继承取消，用 withTaskCancellationHandler 手动透传（口径同
	/// HeatmapMapView.scheduleRender）：快速切档时被顶掉的整包解码要尽早退出，
	/// 否则几个大解码叠在一起抢协作线程池，反而拖慢当前档位真正需要的那次
	private static func decodeTrips(
		from tracks: [ActivityTrack]
	) async throws -> [CompletedTrackTrip] {
		let work = Task.detached(priority: .userInitiated) {
			try await withThrowingTaskGroup(of: (Int, [[CLLocationCoordinate2D]]).self) { group in
				for (index, track) in tracks.enumerated() {
					group.addTask {
						try Task.checkCancellation()
						return (index, sanitizedTrackSegments(decodeTrackCoordinates(track.trackDataJSON)))
					}
				}
				var segmentsByIndex = [[[CLLocationCoordinate2D]]](repeating: [], count: tracks.count)
				for try await (index, segments) in group {
					segmentsByIndex[index] = segments
				}
				return zip(tracks, segmentsByIndex).map { track, segments in
					CompletedTrackTrip(activityId: track.activityId, segments: segments)
				}
			}
		}
		return try await withTaskCancellationHandler {
			try await work.value
		} onCancel: {
			work.cancel()
		}
	}

	/// 拉取指定范围内有效轨迹的原始承载（纯网络，失败原样抛错）
	private static func loadActivityTracks(
		startDate: Int?,
		endDate: Int?
	) async throws -> [ActivityTrack] {
		do {
			let res: ActivityTracksRes = try await ActivityAPI.tracks(
				startDate: startDate,
				endDate: endDate
			).perform()
			return res.activities ?? []
		} catch let error as DecodingError {
			// 与 fetchList 一致：无记录时服务端可能返回 data 为 null，解码错误是确定性的，降级为空数组
			BUDLog("Failed to decode activity tracks: \(error)")
			return []
		}
	}

	/// 游标分页拉取当前用户的有效活动（服务端已按数据充足口径过滤，按开始时间倒序）。
	/// 纯网络不做缓存；翻页契约：续页信号以 hasMore 为准（单页可能不足 10 条甚至 0 条），
	/// hasMore=true 时用 nextCursor 继续翻页
	/// - Parameter cursor: 首页传 nil，下一页原样回传上一页响应的 nextCursor
	static func fetchActivityPage(cursor: String?) async throws -> ActivityPageRes {
		try await ActivityAPI.page(cursor: cursor).perform()
	}

	/// 解码 trackDataJSON 为轨迹分段（镜像编码端的 .secondsSince1970 策略）；
	/// 解码失败返回空数组，由调用方做占位展示
	static func decodeTrackDataJSON(_ json: String) -> [[TrackPoint]] {
		let decoder = JSONDecoder()
		decoder.dateDecodingStrategy = .secondsSince1970
		guard let data = json.data(using: .utf8),
			let segments = try? decoder.decode([[TrackPoint]].self, from: data)
		else {
			BUDLog("Failed to decode trackDataJSON")
			return []
		}
		return segments
	}

	/// trackDataJSON 的最小解码单元：热力渲染只用得到经纬度，
	/// 跳过时间戳/速度/海拔等字段的解析开销（整包解码量大时差距显著）
	private struct TrackCoordinatePoint: Decodable {
		let latitude: Double
		let longitude: Double
	}

	/// 只解出经纬度的轻量解码（Map 热力专用）；解码失败返回空数组
	private static func decodeTrackCoordinates(_ json: String) -> [[CLLocationCoordinate2D]] {
		guard let data = json.data(using: .utf8),
			let segments = try? JSONDecoder().decode([[TrackCoordinatePoint]].self, from: data)
		else {
			BUDLog("Failed to decode trackDataJSON coordinates")
			return []
		}
		return segments.map { segment in
			segment.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
		}
	}

	// MARK: - Track Sanitizing

	/// 相邻两点视为同一连续轨迹的最大跳变（米）：录制按秒级采样，
	/// 公里级跳变只可能是定位毛刺或长时间丢星，直连没有意义
	private static let maxTrackJumpMeters: Double = 1_000

	/// 轨迹坐标清洗：丢掉非法点（非有限值 / 超出经纬度范围 / (0,0) 毛刺），
	/// 相邻两点跳变超过 `maxTrackJumpMeters` 处拆开分段，拆后不足 2 点的分段丢弃。
	/// 历史数据里的毛刺点如果不清洗，会画出横跨地图的直线、把取景镜头拉到洲际视野，
	/// 还会让热力栅格化按跳变距离插值出百万级网格、耗时数分钟
	static func sanitizedTrackSegments(
		_ segments: [[CLLocationCoordinate2D]]
	) -> [[CLLocationCoordinate2D]] {
		var result: [[CLLocationCoordinate2D]] = []
		for segment in segments {
			var current: [CLLocationCoordinate2D] = []
			for coordinate in segment {
				guard isValidTrackCoordinate(coordinate) else { continue }
				if let last = current.last,
					approximateDistanceMeters(from: last, to: coordinate) > maxTrackJumpMeters {
					if current.count >= 2 { result.append(current) }
					current = [coordinate]
				} else {
					current.append(coordinate)
				}
			}
			if current.count >= 2 { result.append(current) }
		}
		return result
	}

	private static func isValidTrackCoordinate(_ coordinate: CLLocationCoordinate2D) -> Bool {
		coordinate.latitude.isFinite && coordinate.longitude.isFinite
			&& abs(coordinate.latitude) <= 90 && abs(coordinate.longitude) <= 180
			&& !(coordinate.latitude == 0 && coordinate.longitude == 0)
	}

	/// 等距圆柱近似的两点距离（米）：只用于毛刺判定，不需要大地测量精度
	private static func approximateDistanceMeters(
		from start: CLLocationCoordinate2D,
		to end: CLLocationCoordinate2D
	) -> Double {
		let midLatRadians = (start.latitude + end.latitude) / 2 * .pi / 180
		let dx = (end.longitude - start.longitude) * 111_320 * cos(midLatRadians)
		let dy = (end.latitude - start.latitude) * 111_320
		return (dx * dx + dy * dy).squareRoot()
	}

	// MARK: - Private

	/// 编码轨迹数据为 JSON 字符串，并保留轨迹分段与有效点顺序。
	private static func encodeTrackDataJSON(
		_ segments: [[CLLocation]],
		fallbackLocation: CLLocation? = LocationManager.shared.currentLocation
	) throws -> String {
		var trackData: [[TrackPoint]] = segments.map { segment -> [TrackPoint] in
			guard segment.count > 1 else {
				return segment.map { TrackPoint(location: $0, speed: $0.speed) }
			}

			return segment.enumerated().compactMap { index, location -> TrackPoint? in
				guard let speed = resolvedSpeed(
					for: location,
					at: index,
					in: segment
				) else {
					return nil
				}
				return TrackPoint(location: location, speed: speed)
			}
		}
		let sourcePointCount = segments.reduce(0) { $0 + $1.count }
		let encodedPointCount = trackData.reduce(0) { $0 + $1.count }
		let droppedPointCount = sourcePointCount - encodedPointCount
		if droppedPointCount > 0 {
			BUDLog("Dropped \(droppedPointCount) track points with invalid speed")
		}
		if trackData.allSatisfy({ $0.isEmpty }) {
			if let fallbackLocation {
				trackData = [[TrackPoint(location: fallbackLocation, speed: fallbackLocation.speed)]]
			} else {
				BUDLog("No track points or current location available for upload")
			}
		}

		let encoder = JSONEncoder()
		encoder.dateEncodingStrategy = .secondsSince1970
		let data = try encoder.encode(trackData)
		return String(decoding: data, as: UTF8.self)
	}

	private static func resolvedSpeed(
		for location: CLLocation,
		at index: Int,
		in segment: [CLLocation]
	) -> Double? {
		if isValidSpeed(location.speed) {
			return location.speed
		}

		if index > segment.startIndex,
			let speed = calculatedSpeed(from: segment[index - 1], to: location) {
			return speed
		}

		let nextIndex = index + 1
		if nextIndex < segment.endIndex {
			return calculatedSpeed(from: location, to: segment[nextIndex])
		}
		return nil
	}

	private static func calculatedSpeed(
		from startLocation: CLLocation,
		to endLocation: CLLocation
	) -> Double? {
		let duration = endLocation.timestamp.timeIntervalSince(startLocation.timestamp)
		guard duration.isFinite, duration > 0 else { return nil }

		let distance = endLocation.distance(from: startLocation)
		guard distance.isFinite, distance > 0 else { return nil }

		// 精度门槛：两点间距的最坏误差 ≈ 两误差圆半径之和（三角不等式）。
		// 位移未显著超出该误差时，差分结果由定位噪声主导（如等灯时两个 ±20m 的
		// fix 相距 40m → 假 144km/h），不产出速度，走 resolvedSpeed 的邻点降级链
		let combinedAccuracy =
			max(0, startLocation.horizontalAccuracy) + max(0, endLocation.horizontalAccuracy)
		guard distance > combinedAccuracy else { return nil }

		let speed = distance / duration
		return isValidSpeed(speed) ? speed : nil
	}

	private static func isValidSpeed(_ speed: Double) -> Bool {
		speed.isFinite && speed > 0
	}

	#if DEBUG

	// MARK: - DEBUG Mock（热力图叠加验证）

	/// 生成 100 条 mock 轨迹验证「越走越深」：
	/// 50 条基本重合（逐点抖动 ~5m）、25 条完全一样、12 条完全一样、5 条完全一样，其余 8 条完全不同。
	/// 全部围绕当前位置（无定位时用默认坐标）生成，便于相机居中后可见。
	private static func generateMockHeatmapTracks() -> [CompletedTrackTrip] {
		let center = LocationManager.shared.currentLocation?.coordinate
			?? CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)

		// 4 条不同方向的基准路线，分别重复 50 / 25 / 12 / 5 次
		let route1 = mockRoute(from: center, seedHeading: 20)
		let route2 = mockRoute(from: center, seedHeading: 110)
		let route3 = mockRoute(from: center, seedHeading: 200)
		let route4 = mockRoute(from: center, seedHeading: 290)

		var segments: [[[CLLocationCoordinate2D]]] = []
		// 50 条基本重合（每个点抖动 ~5m，轨迹整体重叠）
		segments += (0..<50).map { _ in [jittered(route1, meters: 5)] }
		// 25 条完全一样
		segments += (0..<25).map { _ in [route2] }
		// 12 条完全一样
		segments += (0..<12).map { _ in [route3] }
		// 5 条完全一样
		segments += (0..<5).map { _ in [route4] }
		// 8 条完全不同（随机方向）
		segments += (0..<8).map { _ in
			[mockRoute(from: center, seedHeading: Double.random(in: 0..<360))]
		}
		return segments.enumerated().map { index, segs in
			CompletedTrackTrip(activityId: "mock-\(index)", segments: segs)
		}
	}

	/// 从 center 出发、直行+偶尔转弯的一条 mock 路线（约 40 点 / 2.4km）
	private static func mockRoute(
		from center: CLLocationCoordinate2D,
		seedHeading: Double,
		points: Int = 40
	) -> [CLLocationCoordinate2D] {
		var latitude = center.latitude
		var longitude = center.longitude
		var heading = seedHeading
		var straightRemaining = Int.random(in: 6...12)
		let stepMeters = 60.0
		var coordinates: [CLLocationCoordinate2D] = [center]
		for _ in 0..<points {
			straightRemaining -= 1
			if straightRemaining <= 0 {
				heading += ([90.0, -90.0, 45.0, -45.0].randomElement() ?? 90) + .random(in: -6...6)
				straightRemaining = Int.random(in: 6...12)
			} else {
				heading += .random(in: -1.5...1.5)
			}
			let radians = heading * .pi / 180
			latitude += stepMeters * cos(radians) / 111_320
			longitude += stepMeters * sin(radians) / (111_320 * cos(latitude * .pi / 180))
			coordinates.append(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
		}
		return coordinates
	}

	/// 对一条路线逐点做 ±meters 的随机抖动，模拟「基本重合但每点略有不同」
	private static func jittered(
		_ coordinates: [CLLocationCoordinate2D],
		meters: Double
	) -> [CLLocationCoordinate2D] {
		coordinates.map { coordinate in
			let dLat = Double.random(in: -meters...meters) / 111_320
			let dLon = Double.random(in: -meters...meters) / (111_320 * cos(coordinate.latitude * .pi / 180))
			return CLLocationCoordinate2D(
				latitude: coordinate.latitude + dLat,
				longitude: coordinate.longitude + dLon
			)
		}
	}

	#endif
}

extension Notification.Name {
	/// 活动记录发生远端变更（创建/删除成功），userInfo 携带 ActivityChange，供 Home 增量更新缓存
	static let activityRecordsDidChange = Notification.Name(
		"activityRecordsDidChange"
	)
}

/// 活动记录远端变更内容，经 .activityRecordsDidChange 通知的 userInfo 携带
enum ActivityChange {
	/// userInfo 中携带 ActivityChange 的 key
	static let userInfoKey = "change"

	/// 新建成功（携带服务端返回的记录；activityDate 为客户端按 startTime
	/// 自算的本地日 0 点 unix 秒，与 Home/Trends/Heatmap 的本地日 key 同口径）
	case created(Activity, activityDate: Int)
	/// 删除成功（activityDate 为该记录所在日 0 点 unix 秒，来源无法确定时为 nil）
	case deleted(activityId: String, activityDate: Int?)
}
