//
//  BUDHomeViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation
import Combine

/// 首页的ViewModel
class HomeViewModel {
    
    // MARK: - Published Properties
    
    /// 周日历ViewModel
    let weekCalendarViewModel: WeekCalendarViewModel
    
    /// 是否显示空状态
    @Published var isEmptyState: Bool = true
    
    /// 当前选中的日期
    @Published var selectedDate: Date = Date()
    
    /// 活动记录列表
    @Published var activityRecords: [ActivityRecordViewModel] = []
    
    /// 是否使用英里
    let useMiles: Bool = true
    
    // MARK: - Private Properties
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Initialization
    
    init() {
        weekCalendarViewModel = WeekCalendarViewModel()
        setupBindings()
    }
    
    // MARK: - Private Methods
    
    private func setupBindings() {
        // 监听周日历的选中日期变化
        weekCalendarViewModel.$selectedDate
            .sink { [weak self] date in
                self?.selectedDate = date
                self?.loadDataForDate(date)
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public Methods
    
    /// 跳转到指定日期
    func jumpToDate(_ date: Date) {
        weekCalendarViewModel.jumpToDate(date)
    }
    
    /// 获取当前选中的日期
    func getCurrentSelectedDate() -> Date {
        return weekCalendarViewModel.selectedDate
    }
    
    /// 加载指定日期的数据
    func loadDataForDate(_ date: Date) {
        do {
            let records = try ActivityRecordService.shared.getRecords(for: date)
            activityRecords = records.map { ActivityRecordViewModel(from: $0) }
            isEmptyState = activityRecords.isEmpty
            BUDLog("Loaded \(records.count) records for \(date)")
        } catch {
            BUDLog("Failed to load records: \(error)")
            activityRecords = []
            isEmptyState = true
        }
    }
    
    /// 刷新当前日期的数据
    func refreshData() {
        loadDataForDate(selectedDate)
    }
    
    /// 删除活动记录
    /// - Parameter id: 记录ID
    func deleteRecord(id: String) {
        do {
            try ActivityRecordService.shared.delete(by: id)
            // 刷新列表
            refreshData()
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

