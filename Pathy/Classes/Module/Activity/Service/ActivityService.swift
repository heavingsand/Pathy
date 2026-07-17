//
//  ActivityService.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import BUDNetworking
import CoreLocation
import Foundation
import UIKit

enum ActivityService {

	/// 创建一条活动记录：先上传轨迹图（失败直接抛错，不提交创建请求），
	/// 再提交创建请求；成功后广播 .activityRecordsDidChange（携带新记录）供 Home 增量更新缓存。
	/// - Parameter startDate: 开始录制的时刻；nil 时不上传 startTime，服务端使用其当前时间
	static func create(
		title: String,
		notes: String,
		startDate: Date?,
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
		let req = ActivityCreateReq(
			title: title,
			notes: notes,
			startTime: startDate.map { Int($0.timeIntervalSince1970) },
			duration: duration,
			distance: distance,
			trackImageURL: trackImageURL,
			trackDataJSON: trackDataJSON
		)
		let activity: Activity = try await ActivityAPI.create(req).perform()
		// activityDate 以服务端按 startTime + timeZone 计算的值为准，异常未回传时本地兜底
		let activityDate = activity.activityDate ?? Date().activityDayUnixSeconds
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

	/// 按 activityId 拉取单条活动详情（含完整轨迹 trackDataJSON），仅能读取自己的活动
	static func fetchActivity(activityId: String) async throws -> ActivityDetail {
		try await ActivityAPI.detail(activityId: activityId).perform()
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

	/// 按日期范围拉取活动趋势（闭区间，两端为用户时区当天 0 点 unix 秒）：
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

		let speed = distance / duration
		return isValidSpeed(speed) ? speed : nil
	}

	private static func isValidSpeed(_ speed: Double) -> Bool {
		speed.isFinite && speed > 0
	}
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

	/// 新建成功（携带服务端返回的记录；activityDate 以服务端计算值为准，未回传时本地兜底）
	case created(Activity, activityDate: Int)
	/// 删除成功（activityDate 为该记录所在日 0 点 unix 秒，来源无法确定时为 nil）
	case deleted(activityId: String, activityDate: Int?)
}
