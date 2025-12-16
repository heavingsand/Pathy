//
//  BUDHomeViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation
import Combine

/// 首页的ViewModel
class BUDHomeViewModel {
    
    // MARK: - Published Properties
    
    /// 周日历ViewModel
    let weekCalendarViewModel: BUDWeekCalendarViewModel
    
    /// 是否显示空状态
    @Published var isEmptyState: Bool = true
    
    /// 当前选中的日期
    @Published var selectedDate: Date = Date()
    
    // MARK: - Private Properties
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Initialization
    
    init() {
        weekCalendarViewModel = BUDWeekCalendarViewModel()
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
        // TODO: 根据日期加载对应的记录数据
        // 这里暂时保持空状态
        isEmptyState = true
    }
    
    /// 添加新记录
    func addNewRecord() {
        // TODO: 实现添加新记录的逻辑
    }
}

