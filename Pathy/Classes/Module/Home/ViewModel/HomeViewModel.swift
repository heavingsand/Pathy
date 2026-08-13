//
//  BUDHomeViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import Defaults
import Foundation

/// 首页的ViewModel
@MainActor
final class HomeViewModel {

    // MARK: - Properties

    /// 周日历ViewModel（同时驱动列表区按天翻页，共用同一份 selectedDate）
    let weekCalendarViewModel: WeekCalendarViewModel

    /// 是否使用英里（实时读取，单位可在 Profile 页切换）
    var useMiles: Bool { Defaults[.user]?.speedUnit != .kmh }

    /// 按天的活动列表内存缓存（key 为该天 0 点 unix 秒）
    private var recordsCache: [Int: [ActivityRecordViewModel]] = [:]

    /// 正在请求中的天，防止同一天重复发起请求
    private var loadingDayKeys: Set<Int> = []

    /// 活动记录远端变更监听（创建/删除成功后增量更新缓存）
    private var changeObserver: NSObjectProtocol?

    // MARK: - Initialization

    init() {
        weekCalendarViewModel = WeekCalendarViewModel()
        changeObserver = NotificationCenter.default.addObserver(
            forName: .activityRecordsDidChange, object: nil, queue: .main
        ) { [weak self] notification in
            let change = notification.userInfo?[ActivityChange.userInfoKey] as? ActivityChange
            MainActor.assumeIsolated {
                self?.apply(change)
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
        // 从按天缓存反查该记录所在日，随删除通知带出供 Trends 定向失效
        let activityDate = recordsCache.first { _, records in
            records.contains { $0.id == id }
        }?.key
        do {
            try await ActivityService.delete(activityId: id, activityDate: activityDate)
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

    // MARK: - Private

    /// 按变更内容增量更新缓存（只影响变更所在的那一天）；载荷缺失时兜底清空全部
    private func apply(_ change: ActivityChange?) {
        switch change {
        case .created(let activity, let activityDate):
            // 该天已缓存才头插（服务端列表按开始时间倒序，刚录完的活动 startTime≈现在，
            // 头插成立；Generate 的历史时刻行程位置可能短暂不一致，下次全量拉取自然对齐）；
            // 未缓存的天访问时会全量拉取
            recordsCache[activityDate]?
                .insert(ActivityRecordViewModel(from: activity), at: 0)
        case .deleted(let activityId, let activityDate):
            if let activityDate {
                recordsCache[activityDate]?.removeAll { $0.id == activityId }
            } else {
                for (day, records) in recordsCache
                where records.contains(where: { $0.id == activityId }) {
                    recordsCache[day]?.removeAll { $0.id == activityId }
                }
            }
        case nil:
            recordsCache.removeAll()
        }
    }
}
