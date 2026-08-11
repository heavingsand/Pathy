//
//  VideoTaskDatabase.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import Foundation
import Defaults
import WCDBSwift

// MARK: - Domain Models

/// 任务状态（DB 存 rawValue）
enum VideoTaskState: Int, Sendable {
	case waiting = 0
	case rendering = 1
	case completed = 2
}

/// 统一任务模型（DB 行的领域映射），History 列表与 Map 进度条数据源
struct VideoTask: Sendable {
	let id: String
	/// 展示标题，格式 "Jun 21, 2026 - N"（创建时即分配，所有状态统一）
	let title: String
	let createdAt: Date
	let state: VideoTaskState
	/// waiting/rendering 有值（completedChunks 恒为 0，实时续渲进度以 task.json 为准）
	let snapshot: TripVideoTaskSnapshot?
	/// completed 有值
	let fileName: String?

	/// 播放器/分享仍以 TripVideoRecord 为界面类型
	var record: TripVideoRecord? {
		guard state == .completed, let fileName else { return nil }
		return TripVideoRecord(id: id, title: title, fileName: fileName, createdAt: createdAt)
	}
}

// MARK: - WCDB Entity

/// video_task 表行（不外泄，读写经 VideoTaskDatabase 映射为 VideoTask）
private final class VideoTaskEntity: TableCodable {
	var id: String = ""
	var title: String = ""
	/// timeIntervalSince1970
	var createdAt: Double = 0
	var state: Int = VideoTaskState.waiting.rawValue
	/// JSON([PagedActivity])，completed 后清空
	var tripsData: Data? = nil
	/// JSON([String: String])，completed 后清空
	var captionsData: Data? = nil
	var quality: String = VideoQuality.p720.rawValue
	var fileName: String? = nil

	enum CodingKeys: String, CodingTableKey {
		typealias Root = VideoTaskEntity
		case id, title, createdAt, state, tripsData, captionsData, quality, fileName
		nonisolated(unsafe) static let objectRelationalMapping = TableBinding(CodingKeys.self) {
			BindColumnConstraint(id, isPrimary: true)
		}
	}
}

// MARK: - VideoTaskDatabase

/// video_task 表（Documents/TripVideo/tasks.db）：waiting/rendering/completed 全状态统一存储。
/// 队列/History 的唯一数据源；当前任务的断点续渲进度仍走 VideoTaskStore 的 task.json
@MainActor
final class VideoTaskDatabase {

	static let shared = VideoTaskDatabase()
	private static let tableName = "video_task"

	private let database: Database

	private init() {
		database = Database(
			at: VideoTaskStore.rootDirectory.appendingPathComponent("tasks.db").path
		)
	}

	// MARK: - Setup

	/// 建表 + videos.json 一次性导入（AppDelegate 在 restoreIfNeeded 前调用）
	func setup() {
		do {
			try database.create(table: Self.tableName, of: VideoTaskEntity.self)
		} catch {
			Logger.error("[TripVideo] Create video_task table failed: \(error)")
		}
		importLegacyRecordsIfNeeded()
	}

	/// 把旧 videos.json 的成片记录导入为 completed 行（Defaults 标记位保证只执行一次）
	private func importLegacyRecordsIfNeeded() {
		guard !Defaults[.videoHistoryImportedToDB] else { return }
		let records = VideoTaskStore.loadRecords()
		if !records.isEmpty {
			let entities = records.map { record in
				let entity = VideoTaskEntity()
				entity.id = record.id
				entity.title = record.title
				entity.createdAt = record.createdAt.timeIntervalSince1970
				entity.state = VideoTaskState.completed.rawValue
				entity.fileName = record.fileName
				return entity
			}
			do {
				try database.insertOrReplace(entities, intoTable: Self.tableName)
				Logger.info("[TripVideo] Imported \(entities.count) legacy records into DB")
			} catch {
				Logger.error("[TripVideo] Import legacy records failed: \(error)")
				return  // 下次启动重试
			}
		}
		Defaults[.videoHistoryImportedToDB] = true
	}

	// MARK: - Writes

	/// 入队一个排队任务：分配 id / createdAt / 当天序号标题，snapshot.taskId 回填
	func insertWaiting(snapshot: TripVideoTaskSnapshot) -> VideoTask? {
		insert(snapshot: snapshot, state: .waiting)
	}

	/// 收养旧格式 task.json（无 taskId）的进行中任务为 rendering 行
	func adoptLegacyTask(snapshot: TripVideoTaskSnapshot) -> VideoTask? {
		insert(snapshot: snapshot, state: .rendering)
	}

	private func insert(snapshot: TripVideoTaskSnapshot, state: VideoTaskState) -> VideoTask? {
		let now = Date()
		var snapshot = snapshot
		let entity = VideoTaskEntity()
		entity.id = UUID().uuidString
		entity.title = nextTitle(for: now)
		entity.createdAt = now.timeIntervalSince1970
		entity.state = state.rawValue
		entity.tripsData = try? JSONEncoder().encode(snapshot.trips)
		entity.captionsData = try? JSONEncoder().encode(snapshot.captions)
		entity.quality = snapshot.quality.rawValue
		snapshot.taskId = entity.id
		do {
			try database.insert(entity, intoTable: Self.tableName)
		} catch {
			Logger.error("[TripVideo] Insert task failed: \(error)")
			return nil
		}
		return VideoTask(
			id: entity.id,
			title: entity.title,
			createdAt: now,
			state: state,
			snapshot: snapshot,
			fileName: nil
		)
	}

	func updateState(id: String, state: VideoTaskState) {
		guard let entity = entity(id: id) else { return }
		entity.state = state.rawValue
		do {
			try database.insertOrReplace(entity, intoTable: Self.tableName)
		} catch {
			Logger.error("[TripVideo] Update task state failed: \(error)")
		}
	}

	/// 标记成片：state=completed + fileName，清空行程/字幕负载列，返回成片记录
	func complete(id: String, fileName: String) -> TripVideoRecord? {
		guard let entity = entity(id: id) else { return nil }
		entity.state = VideoTaskState.completed.rawValue
		entity.fileName = fileName
		entity.tripsData = nil
		entity.captionsData = nil
		do {
			try database.insertOrReplace(entity, intoTable: Self.tableName)
		} catch {
			Logger.error("[TripVideo] Complete task failed: \(error)")
			return nil
		}
		return TripVideoRecord(
			id: entity.id,
			title: entity.title,
			fileName: fileName,
			createdAt: Date(timeIntervalSince1970: entity.createdAt)
		)
	}

	func delete(id: String) {
		do {
			try database.delete(
				fromTable: Self.tableName,
				where: VideoTaskEntity.Properties.id == id
			)
		} catch {
			Logger.error("[TripVideo] Delete task failed: \(error)")
		}
	}

	// MARK: - Reads

	func task(id: String) -> VideoTask? {
		entity(id: id).map(makeTask(from:))
	}

	/// createdAt 最早的排队任务（FIFO 队头）
	func nextWaiting() -> VideoTask? {
		allEntities()
			.filter { $0.state == VideoTaskState.waiting.rawValue }
			.min { $0.createdAt < $1.createdAt }
			.map(makeTask(from:))
	}

	func renderingTask() -> VideoTask? {
		allEntities()
			.first { $0.state == VideoTaskState.rendering.rawValue }
			.map(makeTask(from:))
	}

	/// 未完成任务数（rendering + waiting），Map 进度条 "1 of N" 的分母
	func activeCount() -> Int {
		allEntities().count { $0.state != VideoTaskState.completed.rawValue }
	}

	/// History 列表：rendering → waiting（createdAt 升序）→ completed（createdAt 降序）
	func allTasksForHistory() -> [VideoTask] {
		let entities = allEntities()
		let rendering = entities
			.filter { $0.state == VideoTaskState.rendering.rawValue }
			.sorted { $0.createdAt < $1.createdAt }
		let waiting = entities
			.filter { $0.state == VideoTaskState.waiting.rawValue }
			.sorted { $0.createdAt < $1.createdAt }
		let completed = entities
			.filter { $0.state == VideoTaskState.completed.rawValue }
			.sorted { $0.createdAt > $1.createdAt }
		return (rendering + waiting + completed).map(makeTask(from:))
	}

	// MARK: - Private

	private func allEntities() -> [VideoTaskEntity] {
		do {
			return try database.getObjects(fromTable: Self.tableName)
		} catch {
			Logger.error("[TripVideo] Fetch tasks failed: \(error)")
			return []
		}
	}

	private func entity(id: String) -> VideoTaskEntity? {
		do {
			return try database.getObject(
				fromTable: Self.tableName,
				where: VideoTaskEntity.Properties.id == id
			)
		} catch {
			Logger.error("[TripVideo] Fetch task failed: \(error)")
			return nil
		}
	}

	private func makeTask(from entity: VideoTaskEntity) -> VideoTask {
		let state = VideoTaskState(rawValue: entity.state) ?? .waiting
		var snapshot: TripVideoTaskSnapshot?
		if state != .completed,
			let tripsData = entity.tripsData,
			let trips = try? JSONDecoder().decode([PagedActivity].self, from: tripsData),
			let quality = VideoQuality(rawValue: entity.quality) {
			let captions = entity.captionsData.flatMap {
				try? JSONDecoder().decode([String: String].self, from: $0)
			}
			snapshot = TripVideoTaskSnapshot(
				trips: trips,
				captions: captions ?? [:],
				quality: quality,
				completedChunks: 0,
				taskId: entity.id
			)
		}
		return VideoTask(
			id: entity.id,
			title: entity.title,
			createdAt: Date(timeIntervalSince1970: entity.createdAt),
			state: state,
			snapshot: snapshot,
			fileName: entity.fileName
		)
	}

	/// 当天序号标题："Jun 21, 2026 - N"。N = 当天已有标题的最大序号 + 1，删除不回填
	/// （若按当天行数计数，删除中间任务后行数回退，新标题会与现存标题重复）
	private func nextTitle(for date: Date) -> String {
		let datePrefix = "\(DateFormatter.budMonthDayYear.string(from: date)) - "
		let maxSequence = allEntities()
			.filter { $0.title.hasPrefix(datePrefix) }
			.compactMap { Int($0.title.dropFirst(datePrefix.count)) }
			.max() ?? 0
		return "\(datePrefix)\(maxSequence + 1)"
	}
}

// MARK: - Defaults

nonisolated extension Defaults.Keys {
	/// videos.json → video_task 表的一次性导入标记
	static let videoHistoryImportedToDB = Key<Bool>("videoHistoryImportedToDB", default: false)
}
