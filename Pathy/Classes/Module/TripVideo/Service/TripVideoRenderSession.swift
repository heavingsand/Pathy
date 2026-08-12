//
//  TripVideoRenderSession.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import AVFoundation
import CoreLocation
import Foundation
@_spi(Experimental) import MapboxMaps
import UIKit

/// 一次足迹视频生成会话：按 chunk（每条行程一个）逐帧渲染，chunk 内再按分片
/// （framesPerPart 帧一个 mp4）落盘；支持取消、前后台暂停恢复与**帧级断点续渲**——
/// 时间轴完全由帧号决定，恢复时纯数学快进相机平滑状态到上个分片边界继续渲
@MainActor
final class TripVideoRenderSession {

	/// 分片大小：300 帧 = 10 秒视频，即被杀后最多重渲 10 秒内容
	private static let framesPerPart = 300

	enum SessionError: Error {
		case emptyTracks
		case cameraUnavailable
		case captureFailed
		case cancelled
		/// 断点落盘失败：继续渲会让账本与磁盘上的分片脱节，只能就地失败交给重试
		case checkpointFailed
	}

	// MARK: - Callbacks

	var onProgress: ((Double) -> Void)?
	/// 成片已落盘 videos/ 目录，参数为文件名；记录登记与 current/ 清理由 manager 负责
	var onCompleted: ((String) -> Void)?
	var onFailed: ((Error) -> Void)?

	// MARK: - Properties

	private var snapshot: TripVideoTaskSnapshot
	private let renderer: TripVideoMapRenderer
	private let pixelSize: CGSize

	private var runTask: Task<Void, Never>?
	private var isCancelled = false
	private var isPaused = false
	/// 失活后置位：下帧先封片推进断点。前台直接杀进程（App 切换器划掉）
	/// 收不到 didEnterBackground，失活是能拿到的最后一个可靠时机
	private var needsCheckpoint = false
	private var resumeContinuation: CheckedContinuation<Void, Never>?
	private var observers: [NSObjectProtocol] = []

	/// 封片临界区的后台任务断言（见 beginKeepAlive）
	private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
	/// 连续瞬时错误的重试次数与退避时长；每次成功封片（有实质进展）即重置
	private var retryCount = 0
	private var retryDelaySeconds = TripVideoRenderSession.initialRetryDelay
	/// renderChunk 退出时对 writer 的异步 cancel；重试前必须等它落定
	private var pendingWriterCancel: Task<Void, Never>?

	/// 连续无进展的瞬时错误重试上限（用来掐死循环，不是总次数上限）
	private static let maxTransientRetries = 3
	private static let initialRetryDelay: Double = 1
	/// 下一轮 renderAllChunks 前丢弃全部分片、断点归零（分片与断点对不上时的唯一出路）
	private var needsFullRestart = false
	/// 每个会话只允许因分片不一致重渲一次，防止「渲完→拼接又对不上」的无限循环
	private var hasRestartedForMismatch = false

	// MARK: - Lifecycle

	init(snapshot: TripVideoTaskSnapshot) {
		self.snapshot = snapshot
		// 竖屏 9:16：画布 360×640 pt，720p ×2 / 1080p ×3
		let scale: CGFloat = snapshot.quality == .p1080 ? 3 : 2
		let sizePoints = CGSize(width: 360, height: 640)
		pixelSize = CGSize(width: sizePoints.width * scale, height: sizePoints.height * scale)
		renderer = TripVideoMapRenderer(
			sizePoints: sizePoints,
			outputScale: scale,
			fps: TripVideoTimeline.fps
		)
		observeAppState()
	}

	deinit {
		observers.forEach { NotificationCenter.default.removeObserver($0) }
	}

	// MARK: - Control

	func start() {
		guard runTask == nil else { return }
		runTask = Task { [weak self] in
			await self?.run()
		}
	}

	func cancel() {
		isCancelled = true
		resumePausedLoop()
		runTask?.cancel()
	}

	// MARK: - App State（Metal 后台会被系统终止，必须暂停帧循环）

	private func observeAppState() {
		let center = NotificationCenter.default
		// 失活不暂停渲染（通知横幅/控制中心也会触发），只标记封片：
		// 此刻编码器仍完全可用，封片必然先于随后的任何终止完成
		observers.append(center.addObserver(
			forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				#if DEBUG
				Logger.info("[TripVideo] willResignActive")
				#endif
				// 断言必须在此刻（仍在前台）申请：进程一旦被挂起就来不及了
				self?.beginKeepAlive()
				self?.needsCheckpoint = true
			}
		})
		observers.append(center.addObserver(
			forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				#if DEBUG
				Logger.info("[TripVideo] didEnterBackground")
				#endif
				self?.isPaused = true
			}
		})
		observers.append(center.addObserver(
			forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				#if DEBUG
				Logger.info("[TripVideo] willEnterForeground")
				#endif
				self?.endKeepAlive()
				self?.isPaused = false
				self?.resumePausedLoop()
			}
		})
	}

	// MARK: - Background Assertion

	/// 申请后台任务断言：从失活到封片完成这段临界区内不能被挂起，
	/// 否则 VideoToolbox 会话被回收，收尾的 finish() 会以 -11847（operationInterrupted）失败。
	/// 与 endKeepAlive 必须成对——超时不释放，系统会直接终止 App
	private func beginKeepAlive() {
		guard backgroundTask == .invalid else { return }
		backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "TripVideoCheckpoint") {
			Task { @MainActor [weak self] in self?.endKeepAlive() }
		}
		#if DEBUG
		Logger.info("[TripVideo] KeepAlive begin (remaining \(Self.backgroundTimeText))")
		#endif
	}

	private func endKeepAlive() {
		guard backgroundTask != .invalid else { return }
		#if DEBUG
		Logger.info("[TripVideo] KeepAlive end (remaining \(Self.backgroundTimeText))")
		#endif
		UIApplication.shared.endBackgroundTask(backgroundTask)
		backgroundTask = .invalid
	}

	#if DEBUG
	/// 剩余后台运行时间；前台时系统返回 .greatestFiniteMagnitude
	private static var backgroundTimeText: String {
		let remaining = UIApplication.shared.backgroundTimeRemaining
		return remaining > 1e6 ? "∞" : String(format: "%.1fs", remaining)
	}
	#endif

	/// 可自动重试的瞬时错误：编码会话被抢占（录屏/投屏/别的 App 导出）或媒体服务重启。
	/// 都是外因，与数据无关，等一下重来即可；错误被 Writer/Composer 各包了一层，逐层解包
	private static func isTransient(_ error: Error) -> Bool {
		if let writerError = error as? VideoChunkWriter.WriterError {
			guard case .writerFailed(let underlying) = writerError, let underlying else { return false }
			return isTransient(underlying)
		}
		if let composerError = error as? TripVideoComposer.ComposerError {
			guard case .exportFailed(let underlying) = composerError, let underlying else { return false }
			return isTransient(underlying)
		}
		let nsError = error as NSError
		guard nsError.domain == AVFoundationErrorDomain else { return false }
		return nsError.code == AVError.Code.operationInterrupted.rawValue
			|| nsError.code == AVError.Code.mediaServicesWereReset.rawValue
	}

	private func waitWhilePaused() async {
		while isPaused, !isCancelled {
			await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
				resumeContinuation = cont
			}
		}
	}

	private func resumePausedLoop() {
		resumeContinuation?.resume()
		resumeContinuation = nil
	}

	// MARK: - Run

	/// 瞬时错误（编码器被抢占等外因）自动重试：重试即再跑一遍 renderAllChunks，
	/// 它会从 snapshot.doneFrames 走既有续渲路径接上，无需额外状态
	private func run() async {
		while true {
			do {
				try await renderAllChunks()
				endKeepAlive()
				return
			} catch is CancellationError {
				renderer.teardown()
				endKeepAlive()
				return
			} catch SessionError.cancelled {
				renderer.teardown()
				endKeepAlive()
				return
			} catch {
				// 分片与断点对不上：拼接出的时长与时间轴算出的对不上，说明磁盘上的分片集合
				// 与 task.json 的断点不一致（如落盘失败导致断点停在旧值，中间缺了整段分片）。
				// 这类失败是确定性的——重试多少次都拿同一批残缺分片拼出同样结果，
				// 唯一出路是丢弃分片从头渲。每个会话只做一次，避免无限重渲
				if let composerError = error as? TripVideoComposer.ComposerError,
					case .durationMismatch = composerError, !hasRestartedForMismatch {
					hasRestartedForMismatch = true
					needsFullRestart = true
					Logger.error("[TripVideo] \(error) — discarding parts and re-rendering from scratch")
					continue
				}
				guard Self.isTransient(error), retryCount < Self.maxTransientRetries, !isCancelled else {
					let reason = Self.isTransient(error) ? "retries exhausted" : "non-retryable"
					Logger.error("[TripVideo] Render session failed (\(reason)): \(error)")
					renderer.teardown()
					endKeepAlive()
					onFailed?(error)
					return
				}
				retryCount += 1
				Logger.info(
					"""
					[TripVideo] Transient encoder error, \
					retry \(retryCount)/\(Self.maxTransientRetries) after \(retryDelaySeconds)s: \(error)
					"""
				)
				// cancelWriting 会删掉同名分片文件，等它落定再重建 writer
				await pendingWriterCancel?.value
				try? await Task.sleep(for: .seconds(retryDelaySeconds))
				retryDelaySeconds = min(retryDelaySeconds * 2, 8)
				if isCancelled {
					renderer.teardown()
					endKeepAlive()
					return
				}
			}
		}
	}

	/// 丢弃已渲分片并把断点归零：分片与断点对不上时，续渲只会重复拼出同样的残片，
	/// 从头渲是唯一能收敛的路径
	private func restartFromScratch(reason: String) {
		Logger.info("[TripVideo] Restarting from scratch: \(reason)")
		snapshot.completedChunks = 0
		snapshot.doneFrames = 0
		snapshot.reportedFrames = 0
		for url in VideoTaskStore.sortedPartURLs() {
			try? FileManager.default.removeItem(at: url)
		}
		VideoTaskStore.saveTask(snapshot)
	}

	private func renderAllChunks() async throws {
		// 1. 拉轨迹（详情有 FileCache 永久缓存）并清洗；重试时复用已解码结果
		let tracks = renderTracks.isEmpty ? try await loadRenderTracks() : renderTracks
		guard !tracks.isEmpty else { throw SessionError.emptyTracks }

		let plans = tracks.enumerated().map { index, track in
			TripVideoTimeline.chunkPlan(
				trackIndex: index,
				track: track,
				previousTrack: index > 0 ? tracks[index - 1] : nil,
				isLast: index == tracks.count - 1
			)
		}
		let totalFrames = plans.reduce(0) { $0 + $1.totalFrames }
		if needsFullRestart {
			// 分片与断点对不上（见 run 的 durationMismatch 分支）
			needsFullRestart = false
			restartFromScratch(reason: "parts inconsistent with checkpoint")
		} else if let persistedTotal = snapshot.totalFrames, persistedTotal != totalFrames {
			// 时间轴护栏：fps/推进速度等参数变更会改变总帧数，旧断点的「帧号 ↔ 内容」映射
			// 随之失效——重置进度并清掉全部旧分片，从头渲，防止错位拼接
			restartFromScratch(reason: "timeline changed (\(persistedTotal) → \(totalFrames) frames)")
		}
		var framesDone = plans.prefix(snapshot.completedChunks).reduce(0) { $0 + $1.totalFrames }
		if snapshot.totalFrames != totalFrames {
			snapshot.totalFrames = totalFrames
			VideoTaskStore.saveTask(snapshot)
		}
		// 帧级断点：doneFrames（绝对帧数，分片边界落盘）换算出首个未完成 chunk 的起始帧
		let resumeFrame = min(
			max(0, (snapshot.doneFrames ?? framesDone) - framesDone),
			snapshot.completedChunks < plans.count ? plans[snapshot.completedChunks].totalFrames : 0
		)

		// 2. 地图就绪 + 装载图层，恢复已完成行程的累积显示
		await renderer.prepare()
		try checkCancelled()
		renderer.loadTracks(tracks)
		renderer.revealTracks(before: snapshot.completedChunks)
		// 断点恢复：光标先落到上一条行程的终点，避免续渲 transition 期间闪现在首条起点
		if snapshot.completedChunks > 0 {
			renderer.moveCursorToEnd(of: snapshot.completedChunks - 1)
		}

		// 3. 逐 chunk 渲染（首个未完成 chunk 从分片边界续渲，其余从 0）
		// 展示进度地钉：恢复后界面从上次已展示的进度起步（实际续渲从 doneFrames 起，
		// 追上地钉前进度条持稳不回退）
		let reportedFloor = min(snapshot.reportedFrames ?? 0, totalFrames)
		var lastReportedPercent = -1
		for index in snapshot.completedChunks..<tracks.count {
			try checkCancelled()
			let plan = plans[index]
			let startFrame = index == snapshot.completedChunks ? resumeFrame : 0
			// 清掉旧格式的整块残留（被杀时写了一半的 chunk-XXX.mp4，会污染拼接）
			try? FileManager.default.removeItem(at: VideoTaskStore.legacyChunkURL(index: index))
			framesDone += startFrame
			try await renderChunk(
				index: index,
				track: tracks[index],
				plan: plan,
				plans: plans,
				startFrame: startFrame,
				chunkBaseFrames: framesDone - startFrame
			) { framesIntoChunk in
				let displayFrames = max(framesDone - startFrame + framesIntoChunk, reportedFloor)
				let progress = Double(displayFrames) / Double(max(1, totalFrames))
				let percent = Int(progress * 100)
				// 取消后任务已清理，落盘会复活 task.json、上报会复活幽灵进度，都不能再做
				if percent != lastReportedPercent, !self.isCancelled {
					lastReportedPercent = percent
					// 展示进度同步落盘：封片外的任何终止（前台强杀/崩溃/Xcode Stop）后，
					// 恢复展示仍能和被杀前界面对齐
					self.snapshot.reportedFrames = displayFrames
					VideoTaskStore.saveTask(self.snapshot)
					self.onProgress?(progress)
				}
			}
			// 取消收敛防护：renderChunk 末次封片期间被取消时不得再写盘
			try checkCancelled()
			framesDone += plan.totalFrames - startFrame
			snapshot.completedChunks = index + 1
			snapshot.doneFrames = framesDone
			// 断点写不进去就必须失败收敛：带着过期账本继续渲，会跳过没有分片覆盖的帧区间，
			// 拼接时才暴露成时长对不上，且重试永远重演同一个结果
			guard VideoTaskStore.saveTask(snapshot) else { throw SessionError.checkpointFailed }
		}

		// 4. 拼接成片（全部分片按文件名序）
		renderer.teardown()
		let fileName = "\(UUID().uuidString).mp4"
		let outputURL = VideoTaskStore.videosDirectory.appendingPathComponent(fileName)
		try FileManager.default.createDirectory(
			at: VideoTaskStore.videosDirectory, withIntermediateDirectories: true
		)
		// 导出同样吃编码器，被切走打断一样会 -11847：整段用断言护住
		beginKeepAlive()
		try await TripVideoComposer.compose(
			chunkURLs: VideoTaskStore.sortedPartURLs(),
			outputURL: outputURL,
			expectedDuration: Double(totalFrames) / Double(TripVideoTimeline.fps)
		)
		endKeepAlive()
		onCompleted?(fileName)
	}

	// MARK: - Chunk Rendering

	private func renderChunk(
		index: Int,
		track: TripRenderTrack,
		plan: TripVideoTimeline.ChunkPlan,
		plans: [TripVideoTimeline.ChunkPlan],
		startFrame: Int,
		chunkBaseFrames: Int,
		reportFrames: @escaping (Int) -> Void
	) async throws {
		guard let riseTarget = renderer.startFollowCamera(trackIndex: index) else {
			throw SessionError.cameraUnavailable
		}
		// overview 取景（含 561 次方位搜索）只有首段开场需要
		var overviewCamera: CameraOptions?
		if plan.hasIntro {
			overviewCamera = renderer.overviewCamera(for: track.allCoordinates)
			guard overviewCamera != nil else { throw SessionError.cameraUnavailable }
		}

		// 段间平移的起点 = 上一段行驶结束时的跟随镜头（确定性重算，断点恢复无缝）
		var transitionFrom: CameraOptions?
		if plan.hasTransition {
			transitionFrom = renderer.finalFollowCamera(
				trackIndex: index - 1,
				driveFrames: plans[index - 1].driveFrames
			)
		}

		let geometry = renderer.trackGeometries[index]
		var followState = renderer.makeFollowState(trackIndex: index)
		var lastCamera: CameraOptions?
		var hasEnteredOverview = false
		let caption = (track.caption?.isEmpty == false) ? track.caption : nil

		// 帧级续渲：时间轴由帧号决定，纯数学快进相机平滑状态到 startFrame
		// （只有 drive 帧影响 followState/lastCamera，逐帧 advanceFollow 与正常渲染同参）
		if startFrame > 0 {
			hasEnteredOverview = startFrame > plan.transitionFrames
			for frame in 0..<startFrame {
				guard case .drive(let travelledT) = plan.phase(at: frame) else { continue }
				lastCamera = renderer.advanceFollow(
					state: &followState,
					trackIndex: index,
					travelled: travelledT * geometry.totalMeters
				) ?? lastCamera
			}
			// 恢复地图侧状态（按断点所处阶段推导）：
			// tail → 行驶已结束（线全显、光标在终点）；
			// transition → 镜头还在飞向本段，光标应停在上一段终点；
			// 其余 → 落到本段起点（drive 首帧会立即按精确进度覆盖）
			switch plan.phase(at: startFrame) {
			case .tail:
				let lastSegment = max(0, geometry.geometries.count - 1)
				renderer.applyDriveTrims(trackIndex: index, segmentIndex: lastSegment, revealed: 1)
				renderer.moveCursorToEnd(of: index)
			case .transition:
				renderer.applyDriveTrims(trackIndex: index, segmentIndex: 0, revealed: 0)
				if index > 0 {
					renderer.moveCursorToEnd(of: index - 1)
				}
			case .overview, .rise, .drive:
				renderer.applyDriveTrims(trackIndex: index, segmentIndex: 0, revealed: 0)
				renderer.moveCursorToStart(of: index)
			}
		}

		// 分片写入：周期边界（framesPerPart）+ 失活/退后台/抓帧失败时立即封片，
		// 每次封片成功即把 doneFrames 推进到已写帧——断点精确到被杀前最后一帧。
		// 深度 1 编码管线：本帧 append 与下一帧渲染重叠，编码耗时被渲染耗时遮蔽
		var writer: VideoChunkWriter?
		var partStartFrame = startFrame
		var pendingAppend: Task<Void, Error>?
		// 静态帧复用：样式计数/相机/caption 均未变时跳过渲染，直接复用上帧图像
		var lastAppliedCamera: CameraOptions?
		var lastImage: UIImage?
		var lastCaptionText: String?
		#if DEBUG
		var statRenderSeconds: Double = 0
		var statRenderedFrames = 0
		var statReusedFrames = 0
		#endif
		defer {
			if let writer {
				// 存住这次 cancel：cancelWriting 会删掉同名分片文件，
				// 重试重建 writer 前必须等它落定（见 run 的重试分支）
				pendingWriterCancel = Task { await writer.cancel() }
			}
		}
		// 等上一帧编码完成（doneFrames 只统计编码已落盘的帧）
		func drainPendingAppend() async throws {
			guard let task = pendingAppend else { return }
			pendingAppend = nil
			try await task.value
		}
		// 收尾当前分片并推进帧级断点；编码/收尾失败 → 丢弃该片并中止 chunk
		// （doneFrames 停在上个断点，分片总是从断点帧开始，重试时同名覆盖不留脏文件）
		func finalizePart(appendedUpTo frame: Int) async throws {
			try await drainPendingAppend()
			guard let activeWriter = writer else { return }
			writer = nil
			do {
				try await activeWriter.finish()
			} catch {
				try? FileManager.default.removeItem(
					at: VideoTaskStore.partURL(chunkIndex: index, startFrame: partStartFrame)
				)
				throw error
			}
			// 取消收敛防护：manager 可能已清目录并拉起下一任务，
			// 此刻再落盘会把已取消任务的 task.json 复活到新任务目录里
			guard !isCancelled else { throw SessionError.cancelled }
			snapshot.doneFrames = chunkBaseFrames + frame
			// 分片已封盘但断点没记上 = 账本与磁盘脱节，必须就地失败（见 saveTask 注释）
			guard VideoTaskStore.saveTask(snapshot) else { throw SessionError.checkpointFailed }
			// 有实质进展就还回重试预算：上限只用来掐「立刻再失败」的死循环
			retryCount = 0
			retryDelaySeconds = Self.initialRetryDelay
			#if DEBUG
			Logger.info("[TripVideo] Checkpoint sealed, doneFrames=\(snapshot.doneFrames ?? 0)")
			#endif
			#if DEBUG
			let rendered = max(1, statRenderedFrames)
			Logger.info(String(
				format: "[TripVideo] part c%03d@%06d: %d frames, render avg %.0fms, reused %d",
				index, partStartFrame, frame - partStartFrame,
				statRenderSeconds / Double(rendered) * 1000, statReusedFrames
			))
			statRenderSeconds = 0
			statRenderedFrames = 0
			statReusedFrames = 0
			#endif
		}

		// 光标预下发：帧 N 的光标在 N-1 帧尾就发出，SDK 后台队列有整帧时间落库，
		// 抓帧前的 waitCursorApplied 因而几乎不实际等待；首帧在此播种
		if let seed = driveCursorCoordinate(plan: plan, geometry: geometry, frame: startFrame) {
			renderer.updateCursor(seed)
		}
		for frame in startFrame..<plan.totalFrames {
			try checkCancelled()
			if isPaused || needsCheckpoint {
				// 失活/退后台先封片：此刻杀 App，断点即停在界面所示进度，不丢已渲内容
				needsCheckpoint = false
				#if DEBUG
				Logger.info("[TripVideo] Checkpoint sealing at frame \(frame)")
				#endif
				// 封片结束（成功或抛错）即释放断言，别把它带进后台停等
				defer { endKeepAlive() }
				try await finalizePart(appendedUpTo: frame)
			}
			await waitWhilePaused()
			try checkCancelled()

			if writer == nil {
				partStartFrame = frame
				writer = try VideoChunkWriter(
					outputURL: VideoTaskStore.partURL(chunkIndex: index, startFrame: frame),
					size: pixelSize,
					fps: TripVideoTimeline.fps
				)
			}

			let phase = plan.phase(at: frame)
			var camera: CameraOptions?
			var currentLabelAlpha: CGFloat = 1
			var showsCaption = false
			var isStaticFrame = false

			let mutationsBefore = renderer.styleMutationCounter

			switch phase {
			case .transition(let t):
				// 段间衔接：从上一段结束镜头直接平移到本段起点跟随镜头（不走开场式取景），
				// 本段起终点标签在平移前段淡入。缓动走 transitionEase：快起、长尾慢落
				currentLabelAlpha = TripVideoTimeline.labelAlpha(overviewT: t)
				camera = TripVideoTimeline.interpolateCamera(
					from: transitionFrom ?? riseTarget,
					to: riseTarget,
					t: t,
					ease: TripVideoTimeline.transitionEase
				)
			case .overview(let t):
				if !hasEnteredOverview {
					hasEnteredOverview = true
					// 光标与揭示进度落到本段起点
					renderer.applyDriveTrims(trackIndex: index, segmentIndex: 0, revealed: 0)
					renderer.moveCursorToStart(of: index)
				} else {
					isStaticFrame = true
				}
				currentLabelAlpha = TripVideoTimeline.labelAlpha(overviewT: t)
				camera = overviewCamera ?? riseTarget
			case .rise(let t):
				// 缓动走 riseEase：末端保留速度，落位后直接接上行驶，不减速到停住
				camera = TripVideoTimeline.interpolateCamera(
					from: overviewCamera ?? riseTarget,
					to: riseTarget,
					t: t,
					ease: TripVideoTimeline.riseEase
				)
			case .drive(let travelledT):
				// 本帧光标已在上帧帧尾预下发（见 driveCursorCoordinate），这里只推 trim 与相机
				let travelled = travelledT * geometry.totalMeters
				let location = geometry.location(atTravelled: travelled)
				if let position = geometry.geometries[location.segmentIndex]
					.position(atDistance: location.distance) {
					renderer.applyDriveTrims(
						trackIndex: index,
						segmentIndex: location.segmentIndex,
						revealed: position.fraction
					)
				}
				camera = renderer.advanceFollow(
					state: &followState,
					trackIndex: index,
					travelled: travelled
				)
				showsCaption = caption != nil
			case .tail:
				camera = lastCamera
				showsCaption = caption != nil
				isStaticFrame = true
			}

			// 相机与上帧相同则不重复下发（同时是静态复用判定的一环）
			var cameraChanged = false
			if let camera {
				if lastAppliedCamera != camera {
					renderer.applyCamera(camera)
					lastAppliedCamera = camera
					cameraChanged = true
				}
				lastCamera = camera
			}

			// snapshotter 后端：标签由引擎图层渲染，这里只刷透明度
			renderer.applyLabelAlphas(currentIndex: index, currentAlpha: currentLabelAlpha)

			let captionText = showsCaption ? caption : nil
			let styleMutated = renderer.styleMutationCounter != mutationsBefore

			let image: UIImage
			if !styleMutated, !cameraChanged, captionText == lastCaptionText,
				let reusable = lastImage {
				// 画面与上帧完全一致（overview 淡入完成后的停留、tail 停格）：零渲染复用
				image = reusable
				#if DEBUG
				statReusedFrames += 1
				#endif
			} else {
				// labelSpecs / 抓帧超时仅 hiddenMapView 后端需要，snapshotter 路径不再构造
				var labels: [TripVideoMapRenderer.LabelSpec] = []
				var timeout: TimeInterval?
				if TripVideoMapRenderer.backend == .hiddenMapView {
					labels = labelSpecs(currentIndex: index, currentAlpha: currentLabelAlpha)
					if frame == startFrame {
						timeout = TripVideoMapRenderer.chunkWarmupTimeout
					} else if isStaticFrame {
						timeout = renderer.staticFrameTimeout
					}
				}
				// 光标就位握手：预下发的更新此刻通常已落库，几乎不等待
				await renderer.waitCursorApplied()
				#if DEBUG
				let renderStart = CFAbsoluteTimeGetCurrent()
				#endif
				guard let captured = await renderer.captureFrame(
					labels: labels,
					caption: captionText.map { TripVideoMapRenderer.CaptionSpec(text: $0) },
					renderTimeout: timeout
				) else {
					// 抓帧失败（多为退后台 Metal 被停）：先保住已渲帧再抛错
					try? await finalizePart(appendedUpTo: frame)
					throw SessionError.captureFailed
				}
				#if DEBUG
				statRenderSeconds += CFAbsoluteTimeGetCurrent() - renderStart
				statRenderedFrames += 1
				#endif
				image = captured
				lastImage = captured
			}
			lastCaptionText = captionText

			guard let activeWriter = writer else { throw SessionError.captureFailed }
			// 管线：先等上一帧编码完，再把本帧交给 writer actor，立即渲下一帧
			try await drainPendingAppend()
			pendingAppend = Task {
				try await activeWriter.append(image: image)
			}
			reportFrames(frame + 1)

			// 预下发下一帧光标（配合 waitCursorApplied，见 TripVideoMapRenderer）
			if let next = driveCursorCoordinate(plan: plan, geometry: geometry, frame: frame + 1) {
				renderer.updateCursor(next)
			}

			// 周期分片边界（或 chunk 末帧）：收片落盘 + 推进帧级断点
			let isPartBoundary = (frame + 1) % Self.framesPerPart == 0
			if isPartBoundary || frame == plan.totalFrames - 1 {
				try await finalizePart(appendedUpTo: frame + 1)
			}
		}
	}

	// MARK: - Cursor

	/// 某帧的行驶光标坐标（非 drive 帧返回 nil）。
	/// 光标更新提前一帧下发（帧尾发下一帧的位置），SDK 的 GeoJSON 异步落库
	/// 得以与本帧编码/属性设置重叠，抓帧前的就位等待趋近于零
	private func driveCursorCoordinate(
		plan: TripVideoTimeline.ChunkPlan,
		geometry: TripVideoMapRenderer.TrackGeometry,
		frame: Int
	) -> CLLocationCoordinate2D? {
		guard frame < plan.totalFrames,
			case .drive(let travelledT) = plan.phase(at: frame) else { return nil }
		let travelled = travelledT * geometry.totalMeters
		let location = geometry.location(atTravelled: travelled)
		return geometry.geometries[location.segmentIndex]
			.position(atDistance: location.distance)?.coordinate
	}

	// MARK: - Labels

	/// 全部行程的渲染输入（labelSpecs 需要跨行程的地名，会话持有）
	private var renderTracks: [TripRenderTrack] = []

	/// 累积标签：已完成行程恒显，当前行程按淡入透明度
	private func labelSpecs(
		currentIndex: Int,
		currentAlpha: CGFloat
	) -> [TripVideoMapRenderer.LabelSpec] {
		var specs: [TripVideoMapRenderer.LabelSpec] = []
		for (index, track) in renderTracks.enumerated() {
			let alpha: CGFloat
			if index < currentIndex {
				alpha = 1
			} else if index == currentIndex {
				alpha = currentAlpha
			} else {
				continue
			}
			if let start = track.startCoordinate {
				specs.append(.init(text: track.startPlace, coordinate: start, alpha: alpha))
			}
			if let end = track.endCoordinate {
				specs.append(.init(text: track.endPlace, coordinate: end, alpha: alpha))
			}
		}
		return specs
	}

	// MARK: - Data

	/// 并发拉取全部行程轨迹并清洗（结果按下标保序，解码/清洗随各任务下放）；
	/// 地名空串按 Unknown 兜底（与列表口径一致）；轨迹为空的行程丢弃
	private func loadRenderTracks() async throws -> [TripRenderTrack] {
		let trips = snapshot.trips
		let captions = snapshot.captions
		let ordered: [TripRenderTrack?] = try await withThrowingTaskGroup(
			of: (Int, TripRenderTrack?).self
		) { group in
			for (index, trip) in trips.enumerated() {
				group.addTask {
					// 轨迹专用接口（轻量，不含详情字段），命中 FileCache 则不发网络请求
					let track = try await ActivityService.fetchActivityTrack(activityId: trip.id)
					let segments = ActivityService.sanitizedTrackSegments(
						ActivityService.decodeTrackDataJSON(track.trackDataJSON).map { $0.map(\.coordinate) }
					)
					guard !segments.isEmpty else { return (index, nil) }
					return (index, TripRenderTrack(
						activityId: trip.id,
						caption: captions[trip.id],
						startPlace: Self.placeText(trip.startPlace),
						endPlace: Self.placeText(trip.endPlace),
						segments: segments
					))
				}
			}
			var buffer = [TripRenderTrack?](repeating: nil, count: trips.count)
			for try await (index, track) in group {
				buffer[index] = track
			}
			return buffer
		}
		let tracks = ordered.compactMap { $0 }
		renderTracks = tracks
		return tracks
	}

	private nonisolated static func placeText(_ place: String?) -> String {
		guard let place, !place.isEmpty else { return "Unknown" }
		return place
	}

	// MARK: - Helpers

	private func checkCancelled() throws {
		if isCancelled || Task.isCancelled {
			throw SessionError.cancelled
		}
	}
}
