//
//  BUDDatePickerViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation
import Combine

/// 日期选择器的ViewModel
class DatePickerViewModel: ObservableObject {

    // MARK: - Published Properties

    /// 当前选中的月份 (1-12)
    @Published var selectedMonth: Int {
        didSet {
            guard !isUpdating else { return }
            recompute()
        }
    }

    /// 当前选中的日 (1-31)
    @Published var selectedDay: Int

    /// 当前选中的年份
    @Published var selectedYear: Int {
        didSet {
            guard !isUpdating else { return }
            recompute()
        }
    }

    /// 可选的月份列表（选中今年时最多到当前月）
    @Published var availableMonths: [Int] = Array(1...12)

    /// 可选的日期列表（选中今年当月时最多到今天）
    @Published var availableDays: [Int] = Array(1...31)

    // MARK: - Private Properties

    private let calendar: Calendar
    private let today: Date
    private let todayYear: Int
    private let todayMonth: Int
    private let todayDay: Int

    /// 防止 recompute 中钳制选中值时重入
    private var isUpdating = false

    // MARK: - Initialization

    init(initialDate: Date = Date()) {
        self.calendar = Calendar.current
        self.today = Date()

        let todayComponents = calendar.dateComponents([.year, .month, .day], from: today)
        self.todayYear = todayComponents.year ?? 2025
        self.todayMonth = todayComponents.month ?? 1
        self.todayDay = todayComponents.day ?? 1

        let components = calendar.dateComponents([.year, .month, .day], from: initialDate)
        self.selectedYear = components.year ?? todayYear
        self.selectedMonth = components.month ?? todayMonth
        self.selectedDay = components.day ?? todayDay

        recompute()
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

    // MARK: - Private Methods

    /// 重新计算可选月份/天数，并把选中值钳制进有效范围（不允许超过今天）
    private func recompute() {
        isUpdating = true
        defer { isUpdating = false }

        // 可选月份：选中今年则最多到当前月，否则 1...12
        if selectedYear == todayYear {
            availableMonths = Array(1...todayMonth)
        } else {
            availableMonths = Array(1...12)
        }
        if let maxMonth = availableMonths.last, selectedMonth > maxMonth {
            selectedMonth = maxMonth
        }

        // 可选天数：当月天数；选中今年当月则最多到今天
        availableDays = computeAvailableDays()
        if let maxDay = availableDays.last, selectedDay > maxDay {
            selectedDay = maxDay
        }
    }

    /// 计算当前 年/月 下的可选天数
    private func computeAvailableDays() -> [Int] {
        var components = DateComponents()
        components.year = selectedYear
        components.month = selectedMonth

        let daysInMonth: Int
        if let date = calendar.date(from: components),
           let range = calendar.range(of: .day, in: .month, for: date) {
            daysInMonth = range.count
        } else {
            daysInMonth = 31
        }

        // 选中今年当月时，最多到今天
        if selectedYear == todayYear && selectedMonth == todayMonth {
            return Array(1...min(daysInMonth, todayDay))
        }
        return Array(1...daysInMonth)
    }
}
