//
//  BUDHomeViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation

/// 首页的ViewModel
class HomeViewModel {

    // MARK: - Properties

    /// 周日历ViewModel（同时驱动列表区按天翻页，共用同一份 selectedDate）
    let weekCalendarViewModel: WeekCalendarViewModel

    /// 是否使用英里
    let useMiles: Bool = true

    // MARK: - Initialization

    init() {
        weekCalendarViewModel = WeekCalendarViewModel()
    }

    // MARK: - Public Methods

    /// 获取指定日期的活动记录（供列表 pager 各页按需读取）
    /// - Parameter date: 目标日期
    /// - Returns: 该日期的活动记录视图模型列表
    func records(for date: Date) -> [ActivityRecordViewModel] {
        do {
            let records = try ActivityRecordService.shared.getRecords(for: date)
            return records.map { ActivityRecordViewModel(from: $0) }
        } catch {
            BUDLog("Failed to load records: \(error)")
            return []
        }
    }

    /// 跳转到指定日期
    func jumpToDate(_ date: Date) {
        weekCalendarViewModel.jumpToDate(date)
    }

    /// 获取当前选中的日期
    func getCurrentSelectedDate() -> Date {
        return weekCalendarViewModel.selectedDate
    }

    /// 删除活动记录
    /// - Parameter id: 记录ID
    func deleteRecord(id: String) {
        do {
            try ActivityRecordService.shared.delete(by: id)
            BUDLog("Deleted record: \(id)")
        } catch {
            BUDLog("Failed to delete record: \(error)")
        }
    }

    /// 添加新记录
    func addNewRecord() {
        // 跳转到地图页面进行记录
    }
}
