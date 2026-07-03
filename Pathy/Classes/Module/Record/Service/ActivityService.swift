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
	/// 再提交创建请求；成功后广播 .activityRecordsDidChange 供 Home 失效缓存。
	static func create(
		title: String,
		notes: String,
		duration: Double,
		distance: Double,
		averageSpeed: Double,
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
			averageSpeed: averageSpeed,
			trackImageURL: trackImageURL,
			trackDataJSON: encodeTrackDataJSON(trackSegments)
		)
		let activity: Activity = try await ActivityAPI.create(req).perform()
		NotificationCenter.default.post(
			name: .activityRecordsDidChange,
			object: nil
		)
		return activity
	}

	/// 删除一条活动记录
	static func delete(activityId: String) async throws {
		try await ActivityAPI.delete(activityId: activityId).perform()
		NotificationCenter.default.post(
			name: .activityRecordsDidChange,
			object: nil
		)
	}

	/// 按天拉取活动列表：成功写入 FileCache；网络失败降级读缓存，缓存也没有才抛错
	static func fetchList(for date: Date) async throws -> [Activity] {
		let day = date.activityDayUnixSeconds
		do {
			let res: ActivityListRes = try await ActivityAPI.list(activityDate: day)
				.perform()
			await FileCache.default.save(
				data: res.activities,
				for: FileCacheKey.activityList(timestamp: day)
			)
			return res.activities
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
	/// 活动记录发生远端变更（创建/删除成功），Home 应失效本地缓存并在下次可见时重新拉取
	static let activityRecordsDidChange = Notification.Name(
		"activityRecordsDidChange"
	)
}
