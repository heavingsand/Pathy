//
//  BUDHomeViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Foundation

/// 首页的ViewModel
@MainActor
final class HomeViewModel {

    // MARK: - Properties

    /// 周日历ViewModel（同时驱动列表区按天翻页，共用同一份 selectedDate）
    let weekCalendarViewModel: WeekCalendarViewModel

    /// 是否使用英里
    let useMiles: Bool = true

    /// 按天的活动列表内存缓存（key 为该天 0 点 unix 秒）
    private var recordsCache: [Int: [ActivityRecordViewModel]] = [:]

    /// 正在请求中的天，防止同一天重复发起请求
    private var loadingDayKeys: Set<Int> = []

    /// 活动记录远端变更监听（创建/删除成功后失效缓存）
    private var changeObserver: NSObjectProtocol?

    // MARK: - Initialization

    init() {
        weekCalendarViewModel = WeekCalendarViewModel()
        changeObserver = NotificationCenter.default.addObserver(
            forName: .activityRecordsDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.recordsCache.removeAll()
            }
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    // MARK: - Public Methods

    /// 获取指定日期的活动记录缓存快照（供列表 pager 各页同步读取）
    /// - Parameter date: 目标日期
    /// - Returns: 该日期的活动记录视图模型列表；nil 表示尚未加载完成（UI 显示 loading），
    ///   由 `loadRecordsIfNeeded` 完成后的回调负责刷新 UI
    func records(for date: Date) -> [ActivityRecordViewModel]? {
        recordsCache[date.activityDayUnixSeconds]
    }

    /// 该天数据缺失时才发起网络请求；完成后写入缓存并回调
    /// - Parameters:
    ///   - date: 目标日期
    ///   - onUpdate: 数据就绪后的回调（主线程）
    func loadRecordsIfNeeded(for date: Date, onUpdate: @escaping () -> Void) {
        let key = date.activityDayUnixSeconds
        guard recordsCache[key] == nil, !loadingDayKeys.contains(key) else { return }
        loadingDayKeys.insert(key)
        Task {
            defer { loadingDayKeys.remove(key) }
            do {
                let activities = try await ActivityService.fetchList(for: date)
                recordsCache[key] = activities.map(ActivityRecordViewModel.init(from:))
                onUpdate()
            } catch {
                BUDLog("Failed to load records: \(error)")
            }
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
    /// - Parameter id: 服务端 activityId
    /// - Returns: 是否删除成功（供调用方决定 UI 动画/错误提示）
    func deleteRecord(id: String) async -> Bool {
        do {
            try await ActivityService.delete(activityId: id)
            return true
        } catch {
            BUDLog("Failed to delete record: \(error)")
            return false
        }
    }

    /// 添加新记录
    func addNewRecord() {
        // 跳转到地图页面进行记录
    }
}
