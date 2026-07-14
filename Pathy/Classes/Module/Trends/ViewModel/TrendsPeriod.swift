//
//  TrendsPeriod.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Foundation

// MARK: - TrendsPeriod

/// 趋势页周期粒度
enum TrendsPeriod: Int, CaseIterable {
	case week
	case month
	case year

	/// 分段选择器标题
	var title: String {
		switch self {
		case .week: return "Week"
		case .month: return "Month"
		case .year: return "Year"
		}
	}

	/// 空状态文案中的周期名词
	var noun: String {
		switch self {
		case .week: return "week"
		case .month: return "month"
		case .year: return "year"
		}
	}

	/// Driving Status 卡片标题
	var statusTitle: String {
		switch self {
		case .week: return "Daily Driving Status"
		case .month: return "Monthly Driving Status"
		case .year: return "Yearly Driving Status"
		}
	}
}

// MARK: - TrendsDateRange

/// 趋势页的一个可选时间范围（一周 / 一月 / 一年），start/end 均为当天 0 点，闭区间
struct TrendsDateRange: Equatable, Hashable {
	let period: TrendsPeriod
	/// 范围首日 0 点（周一 / 每月 1 日 / 1 月 1 日）
	let start: Date
	/// 范围末日 0 点（含）
	let end: Date

	/// 周起始为周一，与 WeekCalendarViewModel 保持一致
	static var calendar: Calendar {
		var cal = Calendar.current
		cal.firstWeekday = 2
		return cal
	}

	/// 日期导航下限：2020-01-01
	static var minDate: Date {
		calendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? Date()
	}

	// MARK: - Construction

	/// 计算包含 anchor 的周期范围
	static func range(containing anchor: Date, period: TrendsPeriod) -> TrendsDateRange {
		let cal = calendar
		let day = cal.startOfDay(for: anchor)
		let start: Date
		let end: Date
		switch period {
		case .week:
			var comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: day)
			comps.weekday = 2
			start = cal.date(from: comps) ?? day
			end = cal.date(byAdding: .day, value: 6, to: start) ?? day
		case .month:
			var comps = cal.dateComponents([.year, .month], from: day)
			comps.day = 1
			start = cal.date(from: comps) ?? day
			let nextMonth = cal.date(byAdding: .month, value: 1, to: start) ?? day
			end = cal.date(byAdding: .day, value: -1, to: nextMonth) ?? day
		case .year:
			let year = cal.component(.year, from: day)
			start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? day
			end = cal.date(from: DateComponents(year: year, month: 12, day: 31)) ?? day
		}
		return TrendsDateRange(period: period, start: start, end: end)
	}

	/// 上一个周期范围；到达下限时返回 nil
	func previous() -> TrendsDateRange? {
		guard !isAtMin else { return nil }
		let cal = Self.calendar
		let anchor: Date?
		switch period {
		case .week: anchor = cal.date(byAdding: .weekOfYear, value: -1, to: start)
		case .month: anchor = cal.date(byAdding: .month, value: -1, to: start)
		case .year: anchor = cal.date(byAdding: .year, value: -1, to: start)
		}
		guard let anchor else { return nil }
		return Self.range(containing: anchor, period: period)
	}

	/// 下一个周期范围；当前范围包含今天时返回 nil
	func next() -> TrendsDateRange? {
		guard !containsToday else { return nil }
		let cal = Self.calendar
		guard let anchor = cal.date(byAdding: .day, value: 1, to: end) else { return nil }
		return Self.range(containing: anchor, period: period)
	}

	/// 从下限到今天的全部范围（升序），供 picker 行数据
	static func allRanges(period: TrendsPeriod) -> [TrendsDateRange] {
		var ranges: [TrendsDateRange] = []
		var current = range(containing: minDate, period: period)
		let last = range(containing: Date(), period: period)
		while current.start <= last.start {
			ranges.append(current)
			guard let next = current.next() else { break }
			current = next
		}
		return ranges
	}

	// MARK: - Bounds

	/// 是否包含今天（下一页按钮置灰依据）
	var containsToday: Bool {
		let today = Self.calendar.startOfDay(for: Date())
		return today >= start && today <= end
	}

	/// 是否已到下限（上一页按钮置灰依据）
	var isAtMin: Bool {
		let minRange = Self.range(containing: Self.minDate, period: period)
		return start <= minRange.start
	}

	// MARK: - Request Params

	/// 开始日期用户时区 0 点 unix 秒
	var startUnix: Int { start.activityDayUnixSeconds }

	/// 结束日期用户时区 0 点 unix 秒
	var endUnix: Int { end.activityDayUnixSeconds }

	// MARK: - Display

	/// 日期选择器标题：
	/// - week：MM/dd - MM/dd；两端只要有一端不在当前年，则两端都带年份 MM/dd/yy
	/// - month：MMMM yyyy；year：yyyy
	var displayTitle: String {
		let cal = Self.calendar
		switch period {
		case .week:
			let currentYear = cal.component(.year, from: Date())
			let showsYear = cal.component(.year, from: start) != currentYear
				|| cal.component(.year, from: end) != currentYear
			let formatter = Self.dateFormatter(format: showsYear ? "MM/dd/yy" : "MM/dd")
			return "\(formatter.string(from: start)) - \(formatter.string(from: end))"
		case .month:
			return Self.dateFormatter(format: "MMMM yyyy").string(from: start)
		case .year:
			return Self.dateFormatter(format: "yyyy").string(from: start)
		}
	}

	private static func dateFormatter(format: String) -> DateFormatter {
		let formatter = DateFormatter()
		formatter.calendar = calendar
		formatter.locale = Locale(identifier: "en_US_POSIX")
		formatter.dateFormat = format
		return formatter
	}
}
