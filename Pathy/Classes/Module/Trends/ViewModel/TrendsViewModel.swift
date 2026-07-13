//
//  TrendsViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Combine
import Foundation
import Defaults

/// 趋势页的ViewModel
@MainActor
final class TrendsViewModel {

	// MARK: - Types

	enum FetchState {
		case fetching
		case fetched
		case failed
	}

	/// Driving Status 卡片中一天的状态
	struct DayStatus: Equatable {
		/// 当月/当周中的日期数字
		let dayNumber: Int
		/// 当天是否有驾驶记录
		let hasRecords: Bool
	}

	// MARK: - Properties

	/// 当前选中的时间范围（驱动全部 UI）
	@Published private(set) var range: TrendsDateRange
	/// 当前范围数据的加载状态
	@Published private(set) var fetchState: FetchState = .fetching
	/// 当前范围内的活动（同一天可能多条，未补零）
	@Published private(set) var activities: [TrendActivity] = []

	/// 是否使用英里
	let useMiles = Defaults[.user]?.speedUnit != .kmh

	/// 周期切换"就近"锚点：切周期时以它计算新范围
	private var anchorDate = Date()

	private lazy var fetchToken = AsyncToken()

	/// 活动记录远端变更监听（创建/删除成功后刷新当前范围）
	private var changeObserver: NSObjectProtocol?

	// MARK: - Initialization

	init() {
		range = TrendsDateRange.range(containing: Date(), period: .week)
		changeObserver = NotificationCenter.default.addObserver(
			forName: .activityRecordsDidChange, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				self?.fetch()
			}
		}
	}

	deinit {
		if let changeObserver {
			NotificationCenter.default.removeObserver(changeObserver)
		}
	}

	// MARK: - Inputs

	/// 切换周期，时间范围保持就近（如 Week 切 Month 落在该周所在月）
	func selectPeriod(_ period: TrendsPeriod) {
		guard period != range.period else { return }
		apply(TrendsDateRange.range(containing: anchorDate, period: period))
	}

	/// 切到上一周/月/年
	func goToPreviousRange() {
		guard let previous = range.previous() else { return }
		apply(previous)
	}

	/// 切到下一周/月/年
	func goToNextRange() {
		guard let next = range.next() else { return }
		apply(next)
	}

	/// 从 picker 选中一个范围
	func selectRange(_ newRange: TrendsDateRange) {
		guard newRange != range else { return }
		apply(newRange)
	}

	/// 拉取当前范围的趋势数据
	func fetch() {
		let current = range
		fetchState = .fetching
		fetchToken.performOnMain { [weak self] in
			guard let self else { return }
			do {
				let activities = try await ActivityService.fetchTrends(
					startDate: current.startUnix,
					endDate: current.endUnix
				)
				guard self.range == current else { return }
				self.activities = activities
				self.fetchState = .fetched
			} catch {
				if error is CancellationError { return }
				BUDLog("Failed to fetch activity trends: \(error)")
				guard self.range == current else { return }
				self.activities = []
				self.fetchState = .failed
			}
		}
	}

	// MARK: - Derived Outputs

	/// 当前范围无任何记录（加载完成后才成立，避免加载中闪空状态）
	var isEmpty: Bool {
		activities.isEmpty && fetchState == .fetched
	}

	/// 空状态文案
	var emptyStateText: (title: String, subtitle: String) {
		let noun = range.period.noun
		return (
			"You didn't record any drives this \(noun).",
			"Swipe to another \(noun) or tap + to start one."
		)
	}

	/// Week：周一到周日 7 天的状态
	var weekDayStatuses: [DayStatus] {
		let cal = TrendsDateRange.calendar
		let activeDays = activeDayKeys
		return (0..<7).compactMap { offset in
			guard let day = cal.date(byAdding: .day, value: offset, to: range.start) else {
				return nil
			}
			return DayStatus(
				dayNumber: cal.component(.day, from: day),
				hasRecords: activeDays.contains(day.activityDayUnixSeconds)
			)
		}
	}

	/// Month：网格前导空位数（当月 1 日相对周一的偏移）+ 每天状态
	var monthDayStatuses: (leadingBlanks: Int, days: [DayStatus]) {
		let cal = TrendsDateRange.calendar
		let activeDays = activeDayKeys
		// weekday: 1=周日…7=周六 → 转为相对周一的偏移 0…6
		let weekday = cal.component(.weekday, from: range.start)
		let leadingBlanks = (weekday + 5) % 7
		let dayCount = (cal.dateComponents([.day], from: range.start, to: range.end).day ?? 0) + 1
		let days = (0..<dayCount).compactMap { offset -> DayStatus? in
			guard let day = cal.date(byAdding: .day, value: offset, to: range.start) else {
				return nil
			}
			return DayStatus(
				dayNumber: offset + 1,
				hasRecords: activeDays.contains(day.activityDayUnixSeconds)
			)
		}
		return (leadingBlanks, days)
	}

	/// Year：1–12 月每月有记录的天数
	var yearActiveDayCounts: [Int] {
		let cal = TrendsDateRange.calendar
		var counts = [Int](repeating: 0, count: 12)
		for dayKey in activeDayKeys {
			let date = Date(timeIntervalSince1970: TimeInterval(dayKey))
			let month = cal.component(.month, from: date)
			counts[month - 1] += 1
		}
		return counts
	}

	/// Trip Overview 柱状图每根柱子的值（已换算为 mi/km）：
	/// week 7 根（按天）/ month N 根（按天）/ year 12 根（按月），缺失桶补零
	var overviewBarValues: [Double] {
		let cal = TrendsDateRange.calendar
		let factor = distanceFactor
		switch range.period {
		case .week, .month:
			let dayCount = range.period == .week
				? 7
				: (cal.dateComponents([.day], from: range.start, to: range.end).day ?? 0) + 1
			let totals = dailyDistanceTotals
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
				let month = cal.component(.month, from: date)
				totals[month - 1] += activity.distance
			}
			return totals.map { $0 * factor }
		}
	}

	// MARK: - Totals

	/// 距离单位
	var distanceUnit: String { useMiles ? "mi" : "km" }

	/// 速度单位
	var speedUnit: String { useMiles ? "mph" : "km/h" }

	/// 总里程文案，如 "12.4 mi"
	var formattedTotalDistance: String {
		String(format: "%.1f %@", totalDistanceMeters * distanceFactor, distanceUnit)
	}

	/// 总时长文案，如 "1h 37m" / "5m 30s"
	var formattedTotalDuration: String {
		Self.formattedDuration(totalDurationSeconds)
	}

	/// 平均速度文案（总距离/总时长），无数据时 "-.- mph"
	var formattedAverageSpeed: String {
		guard totalDurationSeconds > 0 else { return "-.- \(speedUnit)" }
		let speedFactor = useMiles ? 2.237 : 3.6
		let speed = totalDistanceMeters / totalDurationSeconds * speedFactor
		return String(format: "%.1f %@", speed, speedUnit)
	}

	/// Trip Overview 图下的总里程文案，如 "12.1 miles"
	var formattedOverviewDistance: String {
		String(
			format: "%.1f %@",
			totalDistanceMeters * distanceFactor,
			useMiles ? "miles" : "km"
		)
	}

	/// 柱状图气泡里的距离文案（barValue 已是 mi/km）
	func formattedBarDistance(_ barValue: Double) -> String {
		String(format: "%.1f %@", barValue, distanceUnit)
	}

	// MARK: - Private

	private var totalDistanceMeters: Double {
		activities.reduce(0) { $0 + $1.distance }
	}

	private var totalDurationSeconds: Double {
		activities.reduce(0) { $0 + $1.duration }
	}

	private var distanceFactor: Double {
		useMiles ? 1 / 1609.34 : 1 / 1000.0
	}

	/// 有记录的天（用户时区 0 点 unix 秒）集合
	private var activeDayKeys: Set<Int> {
		Set(activities.map(\.activityDate))
	}

	/// 每天的距离合计（米），key 为该天 0 点 unix 秒
	private var dailyDistanceTotals: [Int: Double] {
		activities.reduce(into: [:]) { totals, activity in
			totals[activity.activityDate, default: 0] += activity.distance
		}
	}

	/// 更新范围与锚点并重新拉取
	private func apply(_ newRange: TrendsDateRange) {
		anchorDate = newRange.containsToday ? Date() : newRange.start
		range = newRange
		fetch()
	}

	/// 与详情页一致："Xh Ym" / "Ym Zs"
	private static func formattedDuration(_ duration: TimeInterval) -> String {
		let hours = Int(duration) / 3600
		let minutes = (Int(duration) % 3600) / 60
		let seconds = Int(duration) % 60
		if hours > 0 {
			return String(format: "%dh %dm", hours, minutes)
		}
		return String(format: "%dm %ds", minutes, seconds)
	}
}
