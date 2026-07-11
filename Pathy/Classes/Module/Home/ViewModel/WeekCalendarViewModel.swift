//
//  BUDWeekCalendarViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation
import Combine

/// 单个日期的数据模型
struct BUDDayItem: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let dayNumber: Int          // 日期数字，如 25
    let weekdaySymbol: String   // 周几缩写，如 "M", "T"
    let isToday: Bool           // 是否是今天
    let isFuture: Bool          // 是否是未来日期（不可点击）
    let isSelected: Bool        // 是否被选中
    
    static func == (lhs: BUDDayItem, rhs: BUDDayItem) -> Bool {
        return Calendar.current.isDate(lhs.date, inSameDayAs: rhs.date) &&
               lhs.isSelected == rhs.isSelected
    }
}

/// 一周数据的模型
struct BUDWeekData: Identifiable, Equatable {
    let id = UUID()
    let days: [BUDDayItem]
    let weekStartDate: Date     // 这一周的起始日期（周一）
    
    static func == (lhs: BUDWeekData, rhs: BUDWeekData) -> Bool {
        return Calendar.current.isDate(lhs.weekStartDate, inSameDayAs: rhs.weekStartDate)
    }
}

/// 周日历的ViewModel
class WeekCalendarViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    /// 当前显示的周数据列表（用于左右滑动）
    @Published var weeks: [BUDWeekData] = []
    
    /// 当前显示的周索引
    @Published var currentWeekIndex: Int = 0

    /// 当前选中的日期
    @Published var selectedDate: Date = Date()

    /// 当前显示的天数据列表（用于列表区按天左右翻页，旧 → 今，升序）
    @Published var dayPages: [Date] = []

    /// 当前显示的天索引
    @Published var currentDayIndex: Int = 0

    // MARK: - Private Properties

    private let calendar: Calendar
    private let today: Date

    /// 周几缩写符号（周一到周日）
    private let weekdaySymbols = ["M", "T", "W", "T", "F", "S", "S"]

    /// 初始生成的历史天数（在锚点之前）
    private let pastDaysWindow = 30

    /// 每次向头部追加的历史天数
    private let pastDaysBatch = 15
    
    // MARK: - Initialization
    
    init() {
        var cal = Calendar.current
        cal.firstWeekday = 2    // 设置周一为一周的第一天
        self.calendar = cal
        self.today = Date()
        self.selectedDate = today

        setupInitialWeeks()
        setupInitialDays()
    }
    
    // MARK: - Public Methods
    
    /// 选择某一天
    func selectDay(_ date: Date) {
        // 不允许选择未来日期
        guard !isFutureDate(date) else { return }
        
        selectedDate = date
        refreshAllWeeks()
        syncDayIndex(to: date)
    }

    /// 跳转到指定日期所在的周
    func jumpToDate(_ date: Date) {
        // 不允许跳转到未来的周
        let targetWeekStart = getWeekStartDate(for: date)
        let todayWeekStart = getWeekStartDate(for: today)
        
        if targetWeekStart > todayWeekStart {
            // 目标周在未来，跳转到当前周
            selectedDate = today
        } else {
            // 如果选择的日期是未来日期，选择那一周的最后一个非未来日期
            if isFutureDate(date) {
                selectedDate = today
            } else {
                selectedDate = date
            }
        }
        
        rebuildWeeksAroundDate(selectedDate)
        rebuildDaysAroundDate(selectedDate)
    }

    /// 滑动到指定的天索引（用户左右滑动列表 pager 时调用）
    /// - Parameter index: `dayPages` 中的目标索引
    func scrollToDay(at index: Int) {
        guard index >= 0, index < dayPages.count else { return }

        let date = dayPages[index]
        // 兜底：不允许切到未来日期
        guard !isFutureDate(date) else { return }

        currentDayIndex = index
        selectedDate = date
        // 先刷新周高亮（不产生滚动），再变更 currentWeekIndex 触发带动画的跨周滚动，
        // 避免动画被 weeks 重载（reloadData）打断
        refreshAllWeeks()
        repositionWeek(to: date)

        // 滑动接近头部时加载更多历史天
        if index <= 2 {
            loadMorePastDays()
        }
    }

    /// 滑动到指定的周索引
    func scrollToWeek(at index: Int) {
        guard index >= 0 && index < weeks.count else { return }
        
        let week = weeks[index]
        
        // 检查是否是未来的周
        let todayWeekStart = getWeekStartDate(for: today)
        if week.weekStartDate > todayWeekStart {
            // 不允许滑动到未来的周
            return
        }
        
        currentWeekIndex = index
        
        // 如果需要加载更多历史周
        if index <= 2 {
            loadMorePastWeeks()
        }
    }
    
    /// 检查是否可以滑动到下一周
    func canScrollToNextWeek() -> Bool {
        guard currentWeekIndex < weeks.count - 1 else { return false }
        let nextWeek = weeks[currentWeekIndex + 1]
        let todayWeekStart = getWeekStartDate(for: today)
        return nextWeek.weekStartDate <= todayWeekStart
    }
    
    // MARK: - Private Methods
    
    /// 设置初始的周数据
    private func setupInitialWeeks() {
        rebuildWeeksAroundDate(selectedDate)
    }
    
    /// 重建以指定日期为中心的周数据
    private func rebuildWeeksAroundDate(_ date: Date) {
        // 注意：不要先 removeAll 再赋值——@Published 会发出中间空状态，
        // 视图侧 reload 空数据会使 contentOffset 越界失效，导致后续恢复滚动错位
        let targetWeekStart = getWeekStartDate(for: date)
        let todayWeekStart = getWeekStartDate(for: today)
        
        // 计算从目标周到今天所在周的周数差
        let weeksToToday = calendar.dateComponents([.weekOfYear], from: targetWeekStart, to: todayWeekStart).weekOfYear ?? 0
        
        // 生成过去10周 + 目标周到今天所在周的所有数据
        var allWeeks: [BUDWeekData] = []
        
        // 从目标周往前10周开始，一直生成到今天所在的周
        let startOffset = -10
        let endOffset = max(0, weeksToToday)  // 确保至少包含目标周本身
        
        for i in stride(from: startOffset, through: endOffset, by: 1) {
            if let weekStart = calendar.date(byAdding: .weekOfYear, value: i, to: targetWeekStart) {
                // 不生成未来的周
                if weekStart <= todayWeekStart {
                    let weekData = createWeekData(for: weekStart)
                    allWeeks.append(weekData)
                }
            }
        }
        
        weeks = allWeeks
        
        // 设置当前周索引为目标周
        if let index = weeks.firstIndex(where: { calendar.isDate($0.weekStartDate, inSameDayAs: targetWeekStart) }) {
            currentWeekIndex = index
        } else {
            currentWeekIndex = weeks.count - 1
        }
    }
    
    /// 刷新所有周的数据（主要用于更新选中状态）
    private func refreshAllWeeks() {
        weeks = weeks.map { week in
            createWeekData(for: week.weekStartDate)
        }
    }
    
    /// 加载更多过去的周
    private func loadMorePastWeeks() {
        guard let firstWeek = weeks.first else { return }
        
        var newWeeks: [BUDWeekData] = []
        for i in stride(from: -5, through: -1, by: 1) {
            if let weekStart = calendar.date(byAdding: .weekOfYear, value: i, to: firstWeek.weekStartDate) {
                let weekData = createWeekData(for: weekStart)
                newWeeks.append(weekData)
            }
        }
        
        let previousIndex = currentWeekIndex
        weeks.insert(contentsOf: newWeeks, at: 0)
        currentWeekIndex = previousIndex + newWeeks.count
    }
    
    // MARK: - Day Paging

    /// 设置初始的天数据
    private func setupInitialDays() {
        rebuildDaysAroundDate(selectedDate)
    }

    /// 重建以指定日期为锚点的天数据（生成 `[锚点-pastDaysWindow … 今天]`）
    private func rebuildDaysAroundDate(_ date: Date) {
        let clampedDate = isFutureDate(date) ? today : date
        let anchorStart = calendar.startOfDay(for: clampedDate)
        let todayStart = calendar.startOfDay(for: today)

        guard let windowStart = calendar.date(byAdding: .day, value: -pastDaysWindow, to: anchorStart) else {
            dayPages = [anchorStart]
            currentDayIndex = 0
            return
        }

        var days: [Date] = []
        var cursor = windowStart
        while cursor <= todayStart {
            days.append(cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }

        dayPages = days
        if let index = dayPages.firstIndex(where: { calendar.isDate($0, inSameDayAs: anchorStart) }) {
            currentDayIndex = index
        } else {
            currentDayIndex = max(0, dayPages.count - 1)
        }
    }

    /// 加载更多过去的天，向头部插入并修正当前索引
    private func loadMorePastDays() {
        guard let firstDay = dayPages.first else { return }

        var newDays: [Date] = []
        for offset in stride(from: -pastDaysBatch, through: -1, by: 1) {
            if let day = calendar.date(byAdding: .day, value: offset, to: firstDay) {
                newDays.append(day)
            }
        }
        guard !newDays.isEmpty else { return }

        let previousIndex = currentDayIndex
        dayPages.insert(contentsOf: newDays, at: 0)
        currentDayIndex = previousIndex + newDays.count
    }

    /// 将天索引同步到指定日期：已在窗口内则移动索引，否则重建窗口
    private func syncDayIndex(to date: Date) {
        let dayStart = calendar.startOfDay(for: date)
        if let index = dayPages.firstIndex(where: { calendar.isDate($0, inSameDayAs: dayStart) }) {
            currentDayIndex = index
        } else {
            rebuildDaysAroundDate(date)
        }
    }

    /// 将周索引定位到指定日期所在的周：已加载则直接定位，否则重建周数据
    private func repositionWeek(to date: Date) {
        let weekStart = getWeekStartDate(for: date)
        if let index = weeks.firstIndex(where: { calendar.isDate($0.weekStartDate, inSameDayAs: weekStart) }) {
            currentWeekIndex = index
        } else {
            rebuildWeeksAroundDate(date)
        }
    }

    // MARK: - Week Data Builders

    /// 为指定的周起始日期创建周数据
    private func createWeekData(for weekStart: Date) -> BUDWeekData {
        var days: [BUDDayItem] = []
        
        for dayOffset in 0..<7 {
            if let date = calendar.date(byAdding: .day, value: dayOffset, to: weekStart) {
                let dayItem = createDayItem(for: date, weekdayIndex: dayOffset)
                days.append(dayItem)
            }
        }
        
        return BUDWeekData(days: days, weekStartDate: weekStart)
    }
    
    /// 为指定日期创建日期项
    private func createDayItem(for date: Date, weekdayIndex: Int) -> BUDDayItem {
        let dayNumber = calendar.component(.day, from: date)
        let isToday = calendar.isDateInToday(date)
        let isFuture = isFutureDate(date)
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        
        return BUDDayItem(
            date: date,
            dayNumber: dayNumber,
            weekdaySymbol: weekdaySymbols[weekdayIndex],
            isToday: isToday,
            isFuture: isFuture,
            isSelected: isSelected
        )
    }
    
    /// 获取某个日期所在周的周一日期
    private func getWeekStartDate(for date: Date) -> Date {
        var components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        components.weekday = 2  // 周一
        return calendar.date(from: components) ?? date
    }
    
    /// 判断是否是未来日期
    private func isFutureDate(_ date: Date) -> Bool {
        return calendar.compare(date, to: today, toGranularity: .day) == .orderedDescending
    }
}

