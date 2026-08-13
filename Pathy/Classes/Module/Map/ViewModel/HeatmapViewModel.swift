//
//  HeatmapViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/23.
//

import Combine
import Foundation

/// Map 页个人热力数据源：按选中时间档位拉取有效轨迹，供地图叠加渲染、相机口径与空状态判定。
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

  /// 当前档位内的有效 trip（携带 activityId），按创建倒序（[0] 最近）
  @Published private(set) var trips: [CompletedTrackTrip] = []
  /// 当前档位内是否有可绘制轨迹（供相机取景 / Recenter 判定）
  @Published private(set) var hasRecords = false
  /// 本次会话内是否加载到过任意轨迹；一旦为真不再回落。
  /// 仅供灰底判定——某个档位为空不该整屏置灰
  @Published private(set) var hasEverLoadedRecords = false
  /// 加载态：初次/重试/切档拉取驱动气泡；后台增量刷新不改此状态
  @Published private(set) var loadState: LoadState = .loading
  /// 当前选中的时间档位（内存态：切 Tab 保留，冷启动回到 .week）
  @Published private(set) var range: MapTrackRange = .week

  // MARK: - Private

  private var loadTask: Task<Void, Never>?
  /// 在途整包拉取计数（含静默刷新）：删除记录时据此判断是否需要作废在途响应并重拉
  private var inFlightFetchCount = 0
  private var changeObserver: NSObjectProtocol?
  /// 各档位已拉取到的轨迹（会话级内存缓存）：切回拉过的档位直接复用，不重复请求，
  /// 新鲜度由 `.activityRecordsDidChange` 的增量维护保证。
  /// 刻意不做文件缓存——跨设备增删后旧快照会对不上，冷启动始终以网络为准
  private var tripsByRange: [MapTrackRange: [CompletedTrackTrip]] = [:]
  /// 已发起过首次加载（防止每次进入页面重复发起）
  private var hasStartedInitialLoad = false
  /// 首次加载已成功完成；未完成前不响应通知驱动的增量拉取
  private var hasCompletedInitialLoad = false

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

  /// 首次进入页面时拉取（驱动 loading→loaded/failed 气泡）；已加载过则不重复拉。
  /// 首次加载失败时允许下次进入再试一次（失败气泡也可手动重试）
  func loadIfNeeded() {
    guard !hasStartedInitialLoad || loadState == .failed else { return }
    hasStartedInitialLoad = true
    fetch(showsLoading: true)
  }

  /// 失败气泡点击重试（用当前档位重试）
  func retry() {
    fetch(showsLoading: true)
  }

  /// 切换时间档位：拉过的档位直接用内存缓存（不进加载态、不发请求），没拉过才走网络
  func select(_ range: MapTrackRange) {
    guard range != self.range else { return }
    self.range = range
    hasStartedInitialLoad = true
    guard let cached = tripsByRange[range] else {
      fetch(showsLoading: true)
      return
    }
    // 丢弃可能还在途的上一个档位请求，否则它回来会覆盖当前档位
    loadTask?.cancel()
    trips = cached
    updateRecordFlags()
    loadState = .loaded
  }

  /// 统一拉取。showsLoading=true 驱动气泡；false 为后台静默刷新（不改 loadState、失败仅日志保留旧数据）
  private func fetch(showsLoading: Bool) {
    loadTask?.cancel()
    if showsLoading {
      loadState = .loading
    }
    // 捕获发起时的档位：回包时 self.range 可能已经被切走
    let range = self.range
    let bounds = range.dateBounds
    loadTask = Task { [weak self] in
      guard let self else { return }
      inFlightFetchCount += 1
      defer { inFlightFetchCount -= 1 }
      do {
        let trips = try await ActivityService.fetchCompletedTracks(
          startDate: bounds.start,
          endDate: bounds.end
        )
        if Task.isCancelled { return }
        tripsByRange[range] = trips
        self.trips = trips
        updateRecordFlags()
        hasCompletedInitialLoad = true
        loadState = .loaded
      } catch {
        // 网络层被取消时抛的是 URLError(.cancelled) 而非 CancellationError；
        // 不查 Task.isCancelled 的话，被切档顶掉的旧任务会把新档位的加载期
        // 误置为 .failed，还会让控制器清掉切档取景标记
        if Task.isCancelled || error is CancellationError { return }
        BUDLog("Map heatmap load failed: \(error)")
        if showsLoading {
          // 保留旧 trips 不清空，仅切失败态
          loadState = .failed
        }
      }
    }
  }

  // MARK: - Record Change

  /// 记录变更按 id 就地增删各档位缓存、静默处理（不闪加载气泡、不整取）
  private func apply(_ change: ActivityChange?) {
    switch change {
    case .deleted(let activityId, _):
      // 从所有已缓存档位里按 id 移除，无需网络
      tripsByRange = tripsByRange.mapValues { cached in
        cached.filter { $0.activityId != activityId }
      }
      trips.removeAll { $0.activityId == activityId }
      updateRecordFlags()
      // 在途整包拉取的响应生成于删除之前（仍含该记录），落地会把已删轨迹画回来：
      // 作废在途请求并重拉当前档位（fetch 内部会先 cancel 旧任务）。
      // 原本正带气泡加载时沿用气泡口径，否则失败会卡在 loading 态
      if inFlightFetchCount > 0 {
        fetch(showsLoading: loadState == .loading)
      }

    case .created(let activity, let activityDate):
      // 首次加载还没完成时不抢跑：要么用户还没进过 Map（首次进入会全量拉到新记录），
      // 要么首次加载正在途中，没必要再发一次
      guard hasCompletedInitialLoad else { return }
      Task { [weak self] in
        await self?.applyCreated(activity, activityDate: activityDate)
      }

    case nil:
      // 拿不到变更详情，缓存全部作废后重拉当前档位兜底
      guard hasCompletedInitialLoad else { return }
      tripsByRange.removeAll()
      fetch(showsLoading: false)
    }
  }

  /// 新建行程：轨迹几何取自 create 时写好的详情缓存（零网络），
  /// 插入所有覆盖该日、且已经缓存过的档位（没缓存过的档位下次拉取时自然会带上）
  private func applyCreated(_ activity: Activity, activityDate: Int) async {
    // 详情缓存在 create 成功时已写好，这里命中缓存零网络；
    // 万一 miss（例如别的设备创建的）会退化成一次轻量的详情请求
    guard let detail = try? await ActivityService.fetchActivity(
      activityId: activity.activityId
    ) else { return }

    // 与服务端 /activity/tracks 相同的数据充足口径，不合格的既不进缓存也不渲染
    let segments = ActivityService.decodeTrackDataJSON(detail.trackDataJSON)
    let pointCount = segments.reduce(0) { $0 + $1.count }
    guard pointCount >= 2, detail.distance >= 0.1, detail.duration >= 3 else { return }

    let trip = CompletedTrackTrip(
      activityId: detail.activityId,
      // 与整包拉取同一套清洗口径：丢非法点、按公里级跳变拆段
      segments: ActivityService.sanitizedTrackSegments(segments.map { $0.map(\.coordinate) })
    )
    // 先取快照再改，避免边遍历边改同一个字典
    for key in Array(tripsByRange.keys) where key.contains(activityDate: activityDate) {
      guard var cached = tripsByRange[key] else { continue }
      // 防止通知重复投递导致同一条出现两次
      cached.removeAll { $0.activityId == trip.activityId }
      // 服务端按开始时间倒序，新的在最前
      cached.insert(trip, at: 0)
      tripsByRange[key] = cached
    }
    if let current = tripsByRange[range] {
      trips = current
      updateRecordFlags()
    }
  }

  // MARK: - Private

  /// 依据当前 trips 刷新两个记录标志。`hasEverLoadedRecords` 只置真不回落，
  /// 否则切到空档位会把整屏灰底带出来
  private func updateRecordFlags() {
    hasRecords = trips.contains { $0.segments.contains { $0.count >= 2 } }
    if hasRecords {
      hasEverLoadedRecords = true
    }
  }
}
