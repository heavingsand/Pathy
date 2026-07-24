//
//  HeatmapViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/23.
//

import Combine
import CoreLocation
import Foundation

/// Map 页个人热力数据源：拉取用户全部有效轨迹，供地图叠加渲染、相机口径与空状态判定。
@MainActor
final class HeatmapViewModel: ObservableObject {

  // MARK: - Types

  /// 页面加载态（驱动顶部 loading / 失败气泡）
  enum LoadState: Equatable {
    case loading
    case loaded
    case failed
  }

  // MARK: - Outputs

  /// 全部有效 trip（携带 activityId），按创建倒序（[0] 最近）
  @Published private(set) var trips: [CompletedTrackTrip] = []
  /// 是否有任意已完成 trip 记录（供空状态判定）
  @Published private(set) var hasRecords = false
  /// 加载态：初次/重试拉取驱动气泡；后台增量刷新不改此状态
  @Published private(set) var loadState: LoadState = .loading

  /// 最近一条 trip 的终点（无定位权限时的相机居中口径）
  var recentTripEndpoint: CLLocationCoordinate2D? {
    for segment in trips.first?.segments.reversed() ?? [] {
      if let last = segment.last {
        return last.coordinate
      }
    }
    return nil
  }

  // MARK: - Private

  private var loadTask: Task<Void, Never>?
  private var changeObserver: NSObjectProtocol?

  // MARK: - Lifecycle

  init() {
    changeObserver = NotificationCenter.default.addObserver(
      forName: .activityRecordsDidChange,
      object: nil,
      queue: .main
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

  // MARK: - Load

  /// 初次进入 / 重试：驱动 loading→loaded/failed（顶部气泡）
  func load() {
    fetch(showsLoading: true)
  }

  /// 失败气泡点击重试
  func retry() {
    load()
  }

  /// 统一拉取。showsLoading=true 驱动气泡；false 为后台静默刷新（不改 loadState、失败仅日志保留旧数据）
  private func fetch(showsLoading: Bool) {
    loadTask?.cancel()
    if showsLoading {
      loadState = .loading
    }
    loadTask = Task { [weak self] in
      guard let self else { return }
      do {
        let trips = [CompletedTrackTrip]()
//        let trips = try await ActivityService.fetchAllCompletedTracks()
        if Task.isCancelled { return }
        self.trips = trips
        hasRecords = trips.contains { $0.segments.contains { $0.count >= 2 } }
        loadState = .loaded
      } catch {
        if error is CancellationError { return }
        BUDLog("Map heatmap load failed: \(error)")
        if showsLoading {
          // 保留旧 trips 不清空，仅切失败态
          loadState = .failed
        }
      }
    }
  }

  // MARK: - Record Change

  /// 记录变更按 id 增量、静默处理（不闪加载气泡）
  private func apply(_ change: ActivityChange?) {
    switch change {
    case .deleted(let activityId, _):
      // 按 id 本地移除，无需网络
      trips.removeAll { $0.activityId == activityId }
      hasRecords = trips.contains { $0.segments.contains { $0.count >= 2 } }
    case .created, nil:
      // 新建通知不含轨迹几何 → 静默整取（不显示气泡）
      fetch(showsLoading: false)
    }
  }
}
