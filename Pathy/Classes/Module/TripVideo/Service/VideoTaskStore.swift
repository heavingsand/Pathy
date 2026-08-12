//
//  VideoTaskStore.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import Foundation
import UniformTypeIdentifiers

// MARK: - Models

/// 成片记录（videos.json 索引条目），供播放器/分享命名与后续 History 列表使用
struct TripVideoRecord: Codable, Sendable {
	let id: String
	/// 展示标题，格式 "Jun 21, 2026 - N"（N 为当天第几个）
	let title: String
	let fileName: String
	let createdAt: Date
}

/// 未完成生成任务的持久化快照（task.json），支持杀 App 后续渲
struct TripVideoTaskSnapshot: Codable, Sendable {
	/// 参与生成的行程，已按 startTime 升序（即播放顺序）
	let trips: [PagedActivity]
	/// activityId → caption（仅非空）
	let captions: [String: String]
	let quality: VideoQuality
	/// 已完成落盘的 chunk 数（每条行程一个 chunk）
	var completedChunks: Int
	/// 对应 video_task 表行 id（旧版本 task.json 无此字段，恢复时收养入库）
	var taskId: String?
	/// 已完成落盘的绝对帧数（分片边界更新，chunk 内断点续渲的依据）；旧版本无此字段
	var doneFrames: Int?
	/// 全片总帧数（首次渲染时由时间轴算出后写入，供恢复进度估算）；旧版本无此字段
	var totalFrames: Int?
	/// 界面已展示的进度帧数（随 1% 进度节流落盘）：恢复时进度展示取
	/// max(reportedFrames, doneFrames)，实际续渲位置一律以 doneFrames 为准；旧版本无此字段
	var reportedFrames: Int?
}

// MARK: - VideoTaskStore

/// 足迹视频的磁盘存储：`Documents/TripVideo/`
/// - `current/`：进行中任务的 task.json 与分段 chunk-XXX.mp4
/// - `videos/`：成片 mp4 与 videos.json 索引
/// 视频是大文件，不走 FileCache（其强制 JSON 编码，Data 会膨胀 33%）
enum VideoTaskStore {

	// MARK: - Directories

	static var rootDirectory: URL {
		FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
			.appendingPathComponent("TripVideo", conformingTo: .folder)
	}

	static var currentDirectory: URL {
		rootDirectory.appendingPathComponent("current", conformingTo: .folder)
	}

	static var videosDirectory: URL {
		rootDirectory.appendingPathComponent("videos", conformingTo: .folder)
	}

	private static var taskURL: URL {
		currentDirectory.appendingPathComponent("task.json")
	}

	private static var recordsURL: URL {
		videosDirectory.appendingPathComponent("videos.json")
	}

	/// 旧格式整块 chunk 文件（分片方案之前的产物），仅用于恢复时清理未完成 chunk 的残留
	static func legacyChunkURL(index: Int) -> URL {
		currentDirectory.appendingPathComponent(String(format: "chunk-%03d.mp4", index))
	}

	/// chunk 内分片文件，按分片**起始帧号**命名（分片长度可变：
	/// 周期边界之外，失活/退后台会立即封片，断点可落在任意帧）
	static func partURL(chunkIndex: Int, startFrame: Int) -> URL {
		currentDirectory.appendingPathComponent(
			String(format: "chunk-%03d-part-%06d.mp4", chunkIndex, startFrame)
		)
	}

	/// current/ 下全部视频分片，按文件名排序即播放顺序
	/// （chunk-000-part-000 < chunk-000.mp4 < chunk-001-…，旧整块文件天然归位）
	static func sortedPartURLs() -> [URL] {
		let contents = (try? FileManager.default.contentsOfDirectory(
			at: currentDirectory, includingPropertiesForKeys: nil
		)) ?? []
		return contents
			.filter { $0.lastPathComponent.hasPrefix("chunk-") && $0.pathExtension == "mp4" }
			.sorted { $0.lastPathComponent < $1.lastPathComponent }
	}

	static func videoURL(for record: TripVideoRecord) -> URL {
		videosDirectory.appendingPathComponent(record.fileName)
	}

	/// 删除成片文件（History 页删除记录时调用）
	/// - Note: 文件不存在（如已被系统清理）不视为错误，删除记录仍应继续，故忽略失败
	static func deleteVideo(for record: TripVideoRecord) {
		try? FileManager.default.removeItem(at: videoURL(for: record))
	}

	private static func createDirectoryIfNeeded(_ url: URL) {
		try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
	}

	// MARK: - Task Snapshot

	/// 读取未完成任务；task.json 不存在或损坏返回 nil
	static func loadTask() -> TripVideoTaskSnapshot? {
		guard let data = try? Data(contentsOf: taskURL) else { return nil }
		return try? JSONDecoder().decode(TripVideoTaskSnapshot.self, from: data)
	}

	/// 原子写入任务快照（分片封盘与展示进度每 1% 时更新）
	/// - Returns: 是否写入成功。**断点落盘失败必须被调用方当回事**——
	///   静默失败会让 task.json 停在旧值，续渲据此跳过没有分片覆盖的帧区间，
	///   最终拼接必然时长对不上，且每次重试都拿同一批残片重演，无法自愈
	@discardableResult
	static func saveTask(_ snapshot: TripVideoTaskSnapshot) -> Bool {
		createDirectoryIfNeeded(currentDirectory)
		guard let data = try? JSONEncoder().encode(snapshot) else {
			Logger.error("[TripVideo] Encoding task snapshot failed")
			return false
		}
		do {
			try data.write(to: taskURL, options: .atomic)
			return true
		} catch {
			Logger.error("[TripVideo] Writing task.json failed: \(error)")
			return false
		}
	}

	/// 清理进行中任务（取消 / 完成后调用）
	static func clearCurrentTask() {
		try? FileManager.default.removeItem(at: currentDirectory)
	}

	// MARK: - Records

	/// 旧版索引，仅供 VideoTaskDatabase 一次性导入；成片记录已迁移至 video_task 表
	static func loadRecords() -> [TripVideoRecord] {
		guard let data = try? Data(contentsOf: recordsURL) else { return [] }
		return (try? JSONDecoder().decode([TripVideoRecord].self, from: data)) ?? []
	}
}
