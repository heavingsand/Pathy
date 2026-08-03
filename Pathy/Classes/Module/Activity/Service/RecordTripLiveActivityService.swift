//
//  RecordTripLiveActivityService.swift
//  Pathy
//
//  Created by liujie on 2026/7/31.
//

import Foundation
import ActivityKit

/// 记录行程 Live Activity 的生命周期管理（灵动岛 / 锁屏卡片）
///
/// - Note: App 部署目标为 iOS 16.0，Live Activity 需要 16.2，故所有 ActivityKit 调用都包在
///   `#available` 内，低版本全部 no-op。对外接口不暴露 ActivityKit 类型，避免可用性标注扩散到
///   ViewModel；活动实例用 `Any?` 承载，因为存储属性不能标注 `@available`。
/// - Note: 与 `LocationManager` 一致，仅在主线程使用（调用方是录制页的 ViewModel 与 AppDelegate）。
final class RecordTripLiveActivityService {

	// MARK: - Properties

	/// 当前活动，实际类型为 `ActivityKit.Activity<RecordTripAttributes>`
	private var activityBox: Any?

	/// 单位制在 start 时确定，后续更新复用
	private var useMiles = false

	/// 上次推送时刻（用于限流）
	private var lastPushDate: Date?

	/// 上次推送时的距离/速度展示文案（内容没变就跳过推送）
	private var lastDistanceValue: String?
	private var lastSpeedValue: String?

	/// 最小推送间隔：计时由系统自绘，无需高频推送；每次推送都会整体重建快照，
	/// 会短暂打断计时渲染（肉眼可见的闪动），距离/速度 15 秒刷新一档即可
	private static let minimumPushInterval: TimeInterval = 15

	/// 内容过期时长：超过这个时间没有推送（如 App 被系统杀死），卡片冻结数值
	private static let staleInterval: TimeInterval = 5 * 60

	// MARK: - Public Methods

	/// 创建并展示 Live Activity（只能在前台调用）
	func start(tripName: String, timerAnchor: Date, useMiles: Bool) {
		self.useMiles = useMiles
		lastPushDate = nil
		lastDistanceValue = nil
		lastSpeedValue = nil

		if #available(iOS 16.2, *) {
			// 先清掉上次崩溃/被杀留下的孤儿卡片，避免同时存在多个
			Self.endAll()

			guard ActivityAuthorizationInfo().areActivitiesEnabled else {
				BUDLog("Live Activity disabled by user, skip")
				return
			}

			let state = makeState(
				timerAnchor: timerAnchor,
				pausedAt: nil,
				distance: 0,
				currentSpeed: 0
			)
			do {
				activityBox = try ActivityKit.Activity.request(
					attributes: RecordTripAttributes(tripName: tripName),
					content: makeContent(state: state),
					pushType: nil
				)
				lastPushDate = Date()
				lastDistanceValue = state.distanceValue
				lastSpeedValue = state.speedValue
				BUDLog("Live Activity started")
			} catch {
				// 用户关闭了 Live Activity 权限等情况，仅记录日志，不影响记录流程
				BUDLog("Failed to start Live Activity: \(error)")
			}
		}
	}

	/// 推送最新数据
	/// - Parameter force: 状态切换（暂停/恢复）时传 `true` 跳过限流，立即生效
	func update(
		timerAnchor: Date,
		pausedAt: Date?,
		distance: Double,
		currentSpeed: Double,
		force: Bool = false
	) {
		if #available(iOS 16.2, *) {
			guard let activity = activityBox as? ActivityKit.Activity<RecordTripAttributes> else { return }

			let state = makeState(
				timerAnchor: timerAnchor,
				pausedAt: pausedAt,
				distance: distance,
				currentSpeed: currentSpeed
			)

			if !force {
				if let lastPushDate,
				   Date().timeIntervalSince(lastPushDate) < Self.minimumPushInterval {
					return
				}
				// 展示文案没变就不推：推送会整体重建快照，避免无意义地打断计时渲染
				if state.distanceValue == lastDistanceValue, state.speedValue == lastSpeedValue {
					return
				}
			}
			lastPushDate = Date()
			lastDistanceValue = state.distanceValue
			lastSpeedValue = state.speedValue

			let content = makeContent(state: state)
			Task { await activity.update(content) }
		}
	}

	/// 结束当前 Live Activity（不停留「已完成」态）
	func end() {
		activityBox = nil
		lastPushDate = nil
		lastDistanceValue = nil
		lastSpeedValue = nil
		Self.endAll()
	}

	/// 结束所有残留的记录行程 Live Activity
	///
	/// 记录状态是纯内存态，App 进程结束后卡片只会展示冻结的假数据，因此 App 启动兜底、
	/// App 终止、场景被丢弃时都要清一遍。
	static func endAll() {
		if #available(iOS 16.2, *) {
			for activity in ActivityKit.Activity<RecordTripAttributes>.activities {
				Task { await activity.end(nil, dismissalPolicy: .immediate) }
			}
		}
	}

	// MARK: - Private

	@available(iOS 16.2, *)
	private func makeState(
		timerAnchor: Date,
		pausedAt: Date?,
		distance: Double,
		currentSpeed: Double
	) -> RecordTripAttributes.ContentState {
		RecordTripAttributes.ContentState(
			timerAnchor: timerAnchor,
			pausedAt: pausedAt,
			distance: distance,
			currentSpeed: currentSpeed,
			useMiles: useMiles,
			updatedAt: Date()
		)
	}

	@available(iOS 16.2, *)
	private func makeContent(
		state: RecordTripAttributes.ContentState
	) -> ActivityContent<RecordTripAttributes.ContentState> {
		ActivityContent(
			state: state,
			staleDate: Date().addingTimeInterval(Self.staleInterval)
		)
	}
}
