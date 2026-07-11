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

	/// 创建一条活动记录：先尝试上传轨迹图（失败不阻塞主流程，仅记日志），
	/// 再提交创建请求；成功后广播 .activityRecordsDidChange（携带新记录）供 Home 增量更新缓存。
	static func create(
		title: String,
		notes: String,
		duration: Double,
		distance: Double,
		trackImage: UIImage?,
		trackSegments: [[CLLocationCoordinate2D]]
	) async throws -> Activity {
		var trackImageURL = ""
		if let trackImage, let data = trackImage.jpegData(compressionQuality: 0.8) {
			do {
				trackImageURL = try await AWSService.shared.upload(
					data: data,
					type: .image("jpg")
				)
			} catch {
				BUDLog("Failed to upload track image: \(error)")
			}
		}
		let req = ActivityCreateReq(
			title: title,
			notes: notes,
			activityDate: Date().activityDayUnixSeconds,
			duration: duration,
			distance: distance,
			trackImageURL: trackImageURL,
			trackDataJSON: encodeTrackDataJSON(trackSegments)
		)
		let activity: Activity = try await ActivityAPI.create(req).perform()
		NotificationCenter.default.post(
			name: .activityRecordsDidChange,
			object: nil,
			userInfo: [ActivityChange.userInfoKey: ActivityChange.created(activity)]
		)
		return activity
	}

	/// 删除一条活动记录；成功后广播 .activityRecordsDidChange（携带 activityId）供 Home 增量更新缓存
	static func delete(activityId: String) async throws {
		try await ActivityAPI.delete(activityId: activityId).perform()
		NotificationCenter.default.post(
			name: .activityRecordsDidChange,
			object: nil,
			userInfo: [ActivityChange.userInfoKey: ActivityChange.deleted(activityId: activityId)]
		)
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

	// MARK: - Private

	/// 编码轨迹坐标为 JSON 字符串（[[{"lat":...,"lng":...}]]）
	private static func encodeTrackDataJSON(
		_ segments: [[CLLocationCoordinate2D]]
	) -> String {
		guard !segments.isEmpty else { return "" }
		let raw = segments.map { segment in
			segment.map { ["lat": $0.latitude, "lng": $0.longitude] }
		}
		guard let data = try? JSONSerialization.data(withJSONObject: raw),
			let json = String(data: data, encoding: .utf8)
		else { return "" }
		return json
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

	/// 新建成功（携带服务端返回的完整记录）
	case created(Activity)
	/// 删除成功
	case deleted(activityId: String)
}
