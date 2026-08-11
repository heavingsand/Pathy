//
//  VideoGenerationManager.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import Foundation
import UIKit

/// 视频质量档位，rawValue 即展示文案
enum VideoQuality: String, Codable, Sendable {
	case p720 = "720p"
	case p1080 = "1080p"
}

/// 一次足迹视频生成请求
struct VideoGenerationRequest: Sendable {
	/// 参与生成的行程（按勾选顺序，提交后按实际发生时间重排）
	let trips: [PagedActivity]
	/// activityId → caption（未填写的行程不含键）
	let captions: [String: String]
	let quality: VideoQuality
}

/// 当前渲染任务的状态（队列结构见 VideoTaskDatabase）
enum VideoGenerationState {
	case idle
	/// 生成中（含冷启动恢复后的待续渲），progress 0...1
	case generating(progress: Double)
	/// 当前任务失败待续渲（DB 行回落为 waiting 展示，入口触发重试；排队任务等在其后）
	case failed
}

/// 足迹视频生成任务队列管理器：任务经 VideoTaskDatabase（WCDB）持久化排队，
/// FIFO 逐个渲染（TripVideoRenderSession 客户端离屏渲染），
/// 当前任务的分段与快照落盘（VideoTaskStore）支持杀 App 后断点续渲。
/// 进度经 .videoGenerationStateDidChange 广播（节流 1%），
/// 队列结构变化经 .videoTaskQueueDidChange 广播
@MainActor
final class VideoGenerationManager {

	static let shared = VideoGenerationManager()

	private(set) var state: VideoGenerationState = .idle
	/// 当前渲染中（或失败待续渲）任务的 video_task 行 id
	private(set) var currentTaskId: String?

	private var session: TripVideoRenderSession?
	/// 待续渲快照（冷启动恢复 / 渲染失败保留），等入口触发再实际开渲
	private var pendingSnapshot: TripVideoTaskSnapshot?

	/// Map 进度条 "1 of N" 的分母：rendering(含失败待续渲) + waiting。
	/// 缓存值——进度每 1% 刷一次 UI，不能每次都触发 WCDB 全表读；
	/// 队列结构变化（postQueueDidChange）与冷启动恢复时刷新
	private(set) var remainingTaskCount = 0

	/// 当前任务进度（failed 按已完成 chunk 估算，仅排队时为 0）
	var currentProgress: Double {
		switch state {
		case .generating(let progress):
			return progress
		case .failed:
			guard let snapshot = pendingSnapshot else { return 0 }
			return initialProgress(of: snapshot)
		case .idle:
			return 0
		}
	}

	private init() { }

	// MARK: - Submit / Cancel

	/// 提交生成任务：行程按实际发生时间排序后入队，空闲则立即开渲
	/// - Returns: 入队的任务（入库失败返回 nil），供入口页携带任务 id 进 Creating 页
	@discardableResult
	func submit(_ request: VideoGenerationRequest) -> VideoTask? {
		let sorted = request.trips.sorted { ($0.startTime ?? 0) < ($1.startTime ?? 0) }
		let snapshot = TripVideoTaskSnapshot(
			trips: sorted,
			captions: request.captions.filter { !$0.value.isEmpty },
			quality: request.quality,
			completedChunks: 0,
			taskId: nil
		)
		guard let task = VideoTaskDatabase.shared.insertWaiting(snapshot: snapshot) else {
			Logger.error("[TripVideo] Submit failed: insert task into DB failed")
			return nil
		}
		Logger.info(
			"[TripVideo] Video task enqueued: \(task.title), \(sorted.count) trips, \(request.quality.rawValue)"
		)
		postQueueDidChange()
		startNextIfIdle()
		return task
	}

	/// 取消任务：当前任务终止渲染并清分段后自动开下一个；排队任务仅移除
	func cancel(taskId: String) {
		if taskId == currentTaskId {
			session?.cancel()
			session = nil
			pendingSnapshot = nil
			currentTaskId = nil
			UIApplication.shared.isIdleTimerDisabled = false
			VideoTaskStore.clearCurrentTask()
			VideoTaskDatabase.shared.delete(id: taskId)
			setState(.idle)
			postQueueDidChange()
			Logger.info("[TripVideo] Current video task cancelled")
			startNextIfIdle()
		} else {
			VideoTaskDatabase.shared.delete(id: taskId)
			postQueueDidChange()
			Logger.info("[TripVideo] Waiting video task removed: \(taskId)")
		}
	}

	// MARK: - Restore（杀 App 续渲）

	/// App 启动时调用（须晚于 VideoTaskDatabase.setup）：
	/// 恢复未完成的当前任务为待续渲（不立刻开渲，等入口触发）
	func restoreIfNeeded() {
		// 冷启动首次刷新缓存计数（Map 进度条在任何通知前就可能读它）
		remainingTaskCount = VideoTaskDatabase.shared.activeCount()
		guard case .idle = state, session == nil, pendingSnapshot == nil else { return }
		if var snapshot = VideoTaskStore.loadTask() {
			if snapshot.taskId == nil {
				// 旧格式 task.json（入库前的版本）：收养为 rendering 行并回写 taskId
				guard let task = VideoTaskDatabase.shared.adoptLegacyTask(snapshot: snapshot) else { return }
				snapshot.taskId = task.id
				VideoTaskStore.saveTask(snapshot)
			}
			pendingSnapshot = snapshot
			currentTaskId = snapshot.taskId
			Logger.info(
				"[TripVideo] Restored unfinished task: \(snapshot.completedChunks)/\(snapshot.trips.count) chunks done"
			)
			setState(.generating(progress: initialProgress(of: snapshot)))
		} else if let task = VideoTaskDatabase.shared.renderingTask(), let snapshot = task.snapshot {
			// task.json 丢失但 DB 残留 rendering 行（两次写盘间被杀）：从行负载重建，从头渲
			pendingSnapshot = snapshot
			currentTaskId = task.id
			Logger.info("[TripVideo] Restored rendering task from DB row: \(task.title)")
			setState(.generating(progress: 0))
		}
		// 仅剩 waiting 行时不动，首个入口的 resumeGenerationIfNeeded 会拉起队头
	}

	/// 入口（Map / History / Creating 页）触发：续渲待续任务，或拉起排队队头
	func resumeGenerationIfNeeded() {
		if let snapshot = pendingSnapshot {
			guard session == nil else { return }
			pendingSnapshot = nil
			if let taskId = snapshot.taskId {
				// 失败回落的 waiting 行恢复为 rendering
				VideoTaskDatabase.shared.updateState(id: taskId, state: .rendering)
				postQueueDidChange()
			}
			startSession(with: snapshot)
		} else {
			startNextIfIdle()
		}
	}

	// MARK: - Queue

	/// 空闲（无会话且无待续渲任务）时拉起排队队头
	private func startNextIfIdle() {
		guard session == nil, pendingSnapshot == nil else { return }
		guard let task = VideoTaskDatabase.shared.nextWaiting(), let snapshot = task.snapshot else { return }
		currentTaskId = task.id
		VideoTaskDatabase.shared.updateState(id: task.id, state: .rendering)
		VideoTaskStore.saveTask(snapshot)
		postQueueDidChange()
		Logger.info("[TripVideo] Start next queued task: \(task.title)")
		startSession(with: snapshot)
	}

	// MARK: - Private

	private func startSession(with snapshot: TripVideoTaskSnapshot) {
		setState(.generating(progress: initialProgress(of: snapshot)))
		UIApplication.shared.isIdleTimerDisabled = true
		let session = TripVideoRenderSession(snapshot: snapshot)
		session.onProgress = { [weak self] progress in
			self?.setState(.generating(progress: progress))
		}
		session.onCompleted = { [weak self] fileName in
			guard let self else { return }
			self.session = nil
			UIApplication.shared.isIdleTimerDisabled = false
			let taskId = currentTaskId
			currentTaskId = nil
			VideoTaskStore.clearCurrentTask()
			setState(.idle)
			if let taskId,
				let record = VideoTaskDatabase.shared.complete(id: taskId, fileName: fileName) {
				Logger.info("[TripVideo] Video generation completed: \(record.title)")
				NotificationCenter.default.post(
					name: .videoGenerationTaskDidComplete,
					object: self,
					userInfo: ["record": record]
				)
			}
			postQueueDidChange()
			startNextIfIdle()
		}
		session.onFailed = { [weak self] error in
			guard let self else { return }
			self.session = nil
			UIApplication.shared.isIdleTimerDisabled = false
			// 失败保留 task.json：下次入口触发可从已完成分段继续重试；
			// DB 行回落为 waiting（History 显示 Waiting to start），排队任务等在其后
			pendingSnapshot = VideoTaskStore.loadTask()
			if let taskId = currentTaskId {
				VideoTaskDatabase.shared.updateState(id: taskId, state: .waiting)
			}
			setState(.failed)
			postQueueDidChange()
			Logger.error("[TripVideo] Video generation failed: \(error)")
		}
		self.session = session
		session.start()
	}

	/// 恢复任务的初始进度估算：优先帧级数据——界面已展示进度与已封盘断点取大
	/// （续渲位置仍以 doneFrames 为准，差值部分静默补渲），旧格式快照退回按已完成 chunk 数占比
	private func initialProgress(of snapshot: TripVideoTaskSnapshot) -> Double {
		if let total = snapshot.totalFrames, total > 0,
			snapshot.doneFrames != nil || snapshot.reportedFrames != nil {
			let frames = max(snapshot.doneFrames ?? 0, snapshot.reportedFrames ?? 0)
			return min(1, Double(frames) / Double(total))
		}
		guard !snapshot.trips.isEmpty else { return 0 }
		return Double(snapshot.completedChunks) / Double(snapshot.trips.count)
	}

	private func setState(_ newState: VideoGenerationState) {
		state = newState
		NotificationCenter.default.post(name: .videoGenerationStateDidChange, object: self)
	}

	private func postQueueDidChange() {
		remainingTaskCount = VideoTaskDatabase.shared.activeCount()
		NotificationCenter.default.post(name: .videoTaskQueueDidChange, object: self)
	}
}

// MARK: - Notification

extension Notification.Name {
	/// 当前任务生成状态/进度变化（进度更新按 1% 节流），object 为 VideoGenerationManager
	static let videoGenerationStateDidChange = Notification.Name("videoGenerationStateDidChange")
	/// 任务队列结构变化（入队/取消/完成/开始下一个），object 为 VideoGenerationManager
	static let videoTaskQueueDidChange = Notification.Name("videoTaskQueueDidChange")
	/// 单个任务成片，userInfo["record"] = TripVideoRecord
	static let videoGenerationTaskDidComplete = Notification.Name("videoGenerationTaskDidComplete")
}
