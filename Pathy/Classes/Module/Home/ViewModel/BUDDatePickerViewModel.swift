//
//  BUDDatePickerViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation
import Combine

/// 日期选择器的ViewModel
class BUDDatePickerViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    /// 当前选中的月份 (1-12)
    @Published var selectedMonth: Int {
        didSet {
            updateAvailableDays()
            validateSelectedDay()
        }
    }
    
    /// 当前选中的日 (1-31)
    @Published var selectedDay: Int
    
    /// 当前选中的年份
    @Published var selectedYear: Int {
        didSet {
            updateAvailableDays()
            validateSelectedDay()
        }
    }
    
    /// 可选的日期列表
    @Published var availableDays: [Int] = Array(1...31)
    
    // MARK: - Private Properties
    
    private let calendar: Calendar
    private let today: Date
    
    /// 确认选择的回调
    var onDateSelected: ((Date) -> Void)?
    
    // MARK: - Initialization
    
    init(initialDate: Date = Date()) {
        self.calendar = Calendar.current
        self.today = Date()
        
        let components = calendar.dateComponents([.year, .month, .day], from: initialDate)
        self.selectedYear = components.year ?? 2025
        self.selectedMonth = components.month ?? 12
        self.selectedDay = components.day ?? 1
        
        // 初始化可用天数
        updateAvailableDays()
    }
    
    // MARK: - Public Methods
    
    /// 获取当前选中的日期
    func getSelectedDate() -> Date {
        var components = DateComponents()
        components.year = selectedYear
        components.month = selectedMonth
        components.day = selectedDay
        
        return calendar.date(from: components) ?? today
    }
    
    /// 确认选择
    func confirmSelection() {
        let selectedDate = getSelectedDate()
        
        // 如果选择的日期在未来，返回今天
        if selectedDate > today {
            onDateSelected?(today)
        } else {
            onDateSelected?(selectedDate)
        }
    }
    
    // MARK: - Private Methods
    
    private func updateAvailableDays() {
        var components = DateComponents()
        components.year = selectedYear
        components.month = selectedMonth
        
        if let date = calendar.date(from: components),
           let range = calendar.range(of: .day, in: .month, for: date) {
            availableDays = Array(range)
        } else {
            availableDays = Array(1...31)
        }
    }
    
    private func validateSelectedDay() {
        // 确保选中的日期在有效范围内
        if let maxDay = availableDays.last, selectedDay > maxDay {
            selectedDay = maxDay
        }
        
        // 如果选中的日期是未来日期，限制到今天
        let selectedDate = getSelectedDate()
        if selectedDate > today {
            let todayComponents = calendar.dateComponents([.day], from: today)
            if let todayDay = todayComponents.day,
               calendar.component(.year, from: today) == selectedYear,
               calendar.component(.month, from: today) == selectedMonth {
                selectedDay = todayDay
            }
        }
    }
}
