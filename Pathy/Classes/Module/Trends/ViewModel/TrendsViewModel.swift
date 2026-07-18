//
//  TrendsViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Combine
import Foundation
import Defaults

/// 趋势页的ViewModel：维护当前周期的范围分页窗口与按范围的数据缓存
@MainActor
final class TrendsViewModel {

	// MARK: - Types

	/// Driving Status 卡片中一天的状态
	struct DayStatus: Equatable {
		/// 当月/当周中的日期数字
		let dayNumber: Int
		/// 当天是否有驾驶记录
		let hasRecords: Bool
		/// 当天驾驶距离文案（如 "130.0 mi"），无记录时为 nil；点击日期的气泡展示
		let formattedDistance: String?
	}

	/// Driving Status 卡片的渲染模式
	enum StatusMode {
		case week([DayStatus])
		case month(leadingBlanks: Int, days: [DayStatus])
		case year(activeDayCounts: [Int])
	}

	/// 一页（一个时间范围）的全部卡片数据；nil 表示尚未加载（页面显示骨架屏）
	struct PageData {
		let statusTitle: String
		let statusMode: StatusMode
		/// Total Miles 卡片：总里程 / 总时长 / 均速文案
		let totalDistance: String
		let totalDuration: String
		let averageSpeed: String
		/// Trip Overview 柱值（已换算 mi/km，缺失桶补零）
		let overviewValues: [Double]
		/// Trip Overview 图下总里程文案，如 "12.1 miles"
		let overviewDistance: String
		/// 距离单位（"mi" / "km"）
		let distanceUnit: String
		/// 该范围无任何记录
		let isEmpty: Bool
		let emptyTitle: String
		let emptySubtitle: String
	}

	// MARK: - Properties

	/// 当前周期下的全部可选范围（升序，最后一页为当前周期）
	@Published private(set) var ranges: [TrendsDateRange]

	/// 当前页下标
	@Published private(set) var currentIndex: Int

	/// 当前选中的时间范围（驱动标题/箭头/分段选中）
	@Published private(set) var range: TrendsDateRange

	/// 数据版本号：任一范围的数据到达或缓存失效时自增，驱动可见页刷新
	@Published private(set) var dataVersion = 0

	/// 是否使用英里（实时读取，单位可在 Profile 页切换）
	var useMiles: Bool { Defaults[.user]?.speedUnit != .kmh }

	/// 按范围（含周期）的活动缓存：跨周期切换保留，同一范围只在首次拉取时显示骨架屏
	private var activitiesCache: [TrendsDateRange: [TrendActivity]] = [:]

	/// 请求中的范围，防止同一范围重复发起请求
	private var loadingRanges: Set<TrendsDateRange> = []

	/// 已缓存但数据可能过期的范围（记录删除后标脏）：
	/// 页面继续展示旧数据（不退骨架屏），滑到/可见时静默重拉替换
	private var staleRanges: Set<TrendsDateRange> = []

	/// 周期切换"就近"锚点：切周期时以它计算新范围
	private var anchorDate = Date()

	/// 各周期最后选中的范围：切回该周期时若与当前范围有日期重叠则直接复用，不重算
	private var lastSelectedRanges: [TrendsPeriod: TrendsDateRange] = [:]

	/// 活动记录远端变更监听（创建/删除成功后增量更新缓存）
	private var changeObserver: NSObjectProtocol?

	/// 速度单位变更监听（Profile 页切换后重算可见页展示）
	private var unitObserver: NSObjectProtocol?

	// MARK: - Initialization

	init() {
		let initialRanges = TrendsDateRange.allRanges(period: .week)
		ranges = initialRanges
		currentIndex = max(0, initialRanges.count - 1)
		range = initialRanges.last
			?? TrendsDateRange.range(containing: Date(), period: .week)
		changeObserver = NotificationCenter.default.addObserver(
			forName: .activityRecordsDidChange, object: nil, queue: .main
		) { [weak self] notification in
			let change = notification.userInfo?[ActivityChange.userInfoKey] as? ActivityChange
			MainActor.assumeIsolated {
				self?.apply(change)
			}
		}
		unitObserver = NotificationCenter.default.addObserver(
			forName: .speedUnitDidChange, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				// 数据未变，仅换算口径变化：版本自增驱动可见页按新单位重建
				self?.dataVersion += 1
			}
		}
	}

	deinit {
		if let changeObserver {
			NotificationCenter.default.removeObserver(changeObserver)
		}
		if let unitObserver {
			NotificationCenter.default.removeObserver(unitObserver)
		}
	}

	// MARK: - Inputs

	/// 切换周期：目标周期上次选中的范围与当前范围有日期重叠时直接复用（如 Month 切回 Week，
	/// 原选中周仍有日期落在该月则不换周）；否则时间范围保持就近（如 Week 切 Month 落在该周所在月）。
	/// 各周期缓存保留，已拉取过的范围切回时直接展示不闪骨架屏
	func selectPeriod(_ period: TrendsPeriod) {
		guard period != range.period else { return }
		let newRanges = TrendsDateRange.allRanges(period: period)
		let target: TrendsDateRange
		if let remembered = lastSelectedRanges[period],
			remembered.start <= range.end, remembered.end >= range.start {
			target = remembered
		} else {
			target = TrendsDateRange.range(containing: anchorDate, period: period)
		}
		ranges = newRanges
		applyIndex(
			newRanges.firstIndex(of: target) ?? max(0, newRanges.count - 1)
		)
	}

	/// 切到上一周/月/年
	func goToPreviousRange() {
		applyIndex(currentIndex - 1)
	}

	/// 切到下一周/月/年
	func goToNextRange() {
		applyIndex(currentIndex + 1)
	}

	/// 从 picker 选中一个范围
	func selectRange(_ newRange: TrendsDateRange) {
		guard let index = ranges.firstIndex(of: newRange) else { return }
		applyIndex(index)
	}

	/// 用户左右滑动分页落定后同步页码
	func scrollToRange(at index: Int) {
		applyIndex(index)
	}

	// MARK: - Page Data

	/// 某范围的页面数据快照；nil 表示尚未加载完成（页面显示骨架屏）
	func pageData(for range: TrendsDateRange) -> PageData? {
		guard let activities = activitiesCache[range] else { return nil }
		return makePageData(range: range, activities: activities)
	}

	/// 该范围数据缺失或已标脏时才发起请求；完成后 dataVersion 自增驱动可见页刷新。
	/// 标脏的范围在请求期间继续展示旧数据（不退骨架屏），新数据到达后替换。
	/// 失败时按指数退避自动重试（2s 起、上限 30s），期间未加载的页保持骨架屏（loading）
	func loadPageIfNeeded(for range: TrendsDateRange) {
		guard activitiesCache[range] == nil || staleRanges.contains(range),
			!loadingRanges.contains(range)
		else { return }
		loadingRanges.insert(range)
		Task {
			defer { loadingRanges.remove(range) }
			var retryDelay: Duration = .seconds(2)
			while true {
				do {
					let activities = try await ActivityService.fetchTrends(
						startDate: range.startUnix,
						endDate: range.endUnix
					)
					activitiesCache[range] = activities
					staleRanges.remove(range)
					dataVersion += 1
					return
				} catch {
					if error is CancellationError { return }
					BUDLog("Failed to fetch activity trends, will retry: \(error)")
					try? await Task.sleep(for: retryDelay)
					retryDelay = min(retryDelay * 2, .seconds(30))
					// 重试前确认该范围仍需要：仍在当前周期窗口内，且数据仍缺失/标脏
					// （切走的周期停止重试，回来再触发）
					guard ranges.contains(range),
						activitiesCache[range] == nil || staleRanges.contains(range)
					else { return }
				}
			}
		}
	}

	// MARK: - Private

	/// 更新页码与锚点并预取当前页及左右邻页
	private func applyIndex(_ index: Int) {
		guard ranges.indices.contains(index) else { return }
		if index != currentIndex {
			currentIndex = index
		}
		let newRange = ranges[index]
		if newRange != range {
			range = newRange
		}
		lastSelectedRanges[newRange.period] = newRange
		anchorDate = newRange.containsToday ? Date() : newRange.start
		loadPageIfNeeded(for: newRange)
		if ranges.indices.contains(index - 1) {
			loadPageIfNeeded(for: ranges[index - 1])
		}
		if ranges.indices.contains(index + 1) {
			loadPageIfNeeded(for: ranges[index + 1])
		}
	}

	/// 按变更内容增量更新缓存（记录变更只影响少数几天，避免全量重拉与骨架屏闪烁）
	private func apply(_ change: ActivityChange?) {
		switch change {
		case .created(let activity, let activityDate):
			// 新增记录：直接并入包含该天的已缓存范围（覆盖全部周期），纯本地更新无需请求
			for (cachedRange, activities) in activitiesCache
			where activityDate >= cachedRange.startUnix && activityDate <= cachedRange.endUnix {
				activitiesCache[cachedRange] = activities + [
					TrendActivity(
						activityDate: activityDate,
						distance: activity.distance,
						duration: activity.duration
					)
				]
			}
			dataVersion += 1
		case .deleted(_, let activityDate):
			markStaleAndRefreshCurrent(affectedDate: activityDate)
		case nil:
			// 载荷缺失，变更内容未知：全量兜底
			markStaleAndRefreshCurrent(affectedDate: nil)
		}
	}

	/// 删除后的定向失效：只标脏包含该天的已缓存范围（覆盖全部周期；日期未知则全部标脏），
	/// 保留旧数据展示不退骨架屏；当前页若被标脏立即静默重拉，其余页滑到时再刷新
	private func markStaleAndRefreshCurrent(affectedDate: Int?) {
		if let affectedDate {
			let affected = activitiesCache.keys.filter {
				affectedDate >= $0.startUnix && affectedDate <= $0.endUnix
			}
			guard !affected.isEmpty else { return }
			staleRanges.formUnion(affected)
		} else {
			staleRanges.formUnion(activitiesCache.keys)
		}
		guard ranges.indices.contains(currentIndex) else { return }
		loadPageIfNeeded(for: ranges[currentIndex])
	}

	// MARK: - Derivations

	private func makePageData(
		range: TrendsDateRange,
		activities: [TrendActivity]
	) -> PageData {
		let totalDistanceMeters = activities.reduce(0) { $0 + $1.distance }
		let totalDurationSeconds = activities.reduce(0) { $0 + $1.duration }
		let distanceFactor = useMiles ? 1 / 1609.34 : 1 / 1000.0
		let distanceUnit = useMiles ? "mi" : "km"
		let speedUnit = useMiles ? "mph" : "km/h"

		let averageSpeed: String
		if totalDurationSeconds > 0 {
			let speedFactor = useMiles ? 2.237 : 3.6
			let speed = totalDistanceMeters / totalDurationSeconds * speedFactor
			averageSpeed = String(format: "%.1f %@", speed, speedUnit)
		} else {
			averageSpeed = "-.- \(speedUnit)"
		}

		let noun = range.period.noun
		return PageData(
			statusTitle: range.period.statusTitle,
			statusMode: statusMode(for: range, activities: activities),
			totalDistance: String(
				format: "%.1f %@", totalDistanceMeters * distanceFactor, distanceUnit
			),
			totalDuration: Self.formattedDuration(totalDurationSeconds),
			averageSpeed: averageSpeed,
			overviewValues: overviewValues(for: range, activities: activities),
			overviewDistance: String(
				format: "%.1f %@",
				totalDistanceMeters * distanceFactor,
				useMiles ? "miles" : "km"
			),
			distanceUnit: distanceUnit,
			isEmpty: activities.isEmpty,
			emptyTitle: "You didn't record any drives this \(noun).",
			emptySubtitle: "Swipe to another \(noun) or tap + to start one."
		)
	}

	/// Driving Status 卡片数据：week 7 天 / month 前导空位 + N 天 / year 12 个月活跃天数
	private func statusMode(
		for range: TrendsDateRange,
		activities: [TrendActivity]
	) -> StatusMode {
		let cal = TrendsDateRange.calendar
		let activeDays = Set(activities.map(\.activityDate))
		// 每天距离合计（米），供点击日期的气泡展示
		let dailyTotals: [Int: Double] = activities.reduce(into: [:]) { totals, activity in
			totals[activity.activityDate, default: 0] += activity.distance
		}
		let factor = useMiles ? 1 / 1609.34 : 1 / 1000.0
		let unit = useMiles ? "mi" : "km"
		func dayStatus(dayNumber: Int, day: Date) -> DayStatus {
			let key = day.activityDayUnixSeconds
			let hasRecords = activeDays.contains(key)
			return DayStatus(
				dayNumber: dayNumber,
				hasRecords: hasRecords,
				formattedDistance: hasRecords
					? String(format: "%.1f %@", (dailyTotals[key] ?? 0) * factor, unit)
					: nil
			)
		}
		switch range.period {
		case .week:
			let days = (0..<7).compactMap { offset -> DayStatus? in
				guard let day = cal.date(byAdding: .day, value: offset, to: range.start) else {
					return nil
				}
				return dayStatus(dayNumber: cal.component(.day, from: day), day: day)
			}
			return .week(days)
		case .month:
			// weekday: 1=周日…7=周六 → 转为相对周一的偏移 0…6
			let weekday = cal.component(.weekday, from: range.start)
			let leadingBlanks = (weekday + 5) % 7
			let dayCount = Self.dayCount(of: range)
			let days = (0..<dayCount).compactMap { offset -> DayStatus? in
				guard let day = cal.date(byAdding: .day, value: offset, to: range.start) else {
					return nil
				}
				return dayStatus(dayNumber: offset + 1, day: day)
			}
			return .month(leadingBlanks: leadingBlanks, days: days)
		case .year:
			var counts = [Int](repeating: 0, count: 12)
			for dayKey in activeDays {
				let date = Date(timeIntervalSince1970: TimeInterval(dayKey))
				counts[cal.component(.month, from: date) - 1] += 1
			}
			return .year(activeDayCounts: counts)
		}
	}

	/// Trip Overview 柱值：week 7 根 / month N 根（按天）/ year 12 根（按月），缺失桶补零
	private func overviewValues(
		for range: TrendsDateRange,
		activities: [TrendActivity]
	) -> [Double] {
		let cal = TrendsDateRange.calendar
		let factor = useMiles ? 1 / 1609.34 : 1 / 1000.0
		switch range.period {
		case .week, .month:
			let dayCount = range.period == .week ? 7 : Self.dayCount(of: range)
			let totals: [Int: Double] = activities.reduce(into: [:]) { result, activity in
				result[activity.activityDate, default: 0] += activity.distance
			}
			return (0..<dayCount).map { offset in
				guard let day = cal.date(byAdding: .day, value: offset, to: range.start) else {
					return 0
				}
				return (totals[day.activityDayUnixSeconds] ?? 0) * factor
			}
		case .year:
			var totals = [Double](repeating: 0, count: 12)
			for activity in activities {
				let date = Date(timeIntervalSince1970: TimeInterval(activity.activityDate))
				totals[cal.component(.month, from: date) - 1] += activity.distance
			}
			return totals.map { $0 * factor }
		}
	}

	/// 范围覆盖的天数（含两端）
	private static func dayCount(of range: TrendsDateRange) -> Int {
		let cal = TrendsDateRange.calendar
		return (cal.dateComponents([.day], from: range.start, to: range.end).day ?? 0) + 1
	}

	/// "Xh Ym" / "Ym Zs"；不足 1 分钟只显示 "Zs"
	private static func formattedDuration(_ duration: TimeInterval) -> String {
		let hours = Int(duration) / 3600
		let minutes = (Int(duration) % 3600) / 60
		let seconds = Int(duration) % 60
		if hours > 0 {
			return String(format: "%dh %dm", hours, minutes)
		}
		if minutes > 0 {
			return String(format: "%dm %ds", minutes, seconds)
		}
		return String(format: "%ds", seconds)
	}
}
