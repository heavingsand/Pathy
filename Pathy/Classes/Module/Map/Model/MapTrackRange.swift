//
//  MapTrackRange.swift
//  Pathy
//
//  Created by liujie on 2026/7/31.
//

import Foundation

// MARK: - MapTrackRange

/// Map 页轨迹的时间粒度档位。Week→Month→Year 与 Trends 页同为升序，
/// All（看全部历史）追加在末尾；数据量大加载耗时长，不作为默认档
enum MapTrackRange: Int, CaseIterable {
  case week
  case month
  case year
  case all

  /// 分段控件标题
  var title: String {
    switch self {
    case .week: return "Week"
    case .month: return "Month"
    case .year: return "Year"
    case .all: return "All"
    }
  }

  /// tracks 接口的日期参数（用户时区当天 0 点 unix 秒，闭区间）；
  /// 自然周 / 自然月 / 自然年口径复用 `TrendsDateRange`（周起始为周一，与首页周日历一致），
  /// `.all` 两端都不限
  var dateBounds: (start: Int?, end: Int?) {
    guard let period = trendsPeriod else { return (nil, nil) }
    let range = TrendsDateRange.range(containing: Date(), period: period)
    return (range.startUnix, range.endUnix)
  }

  /// 该档位范围是否覆盖某活动日（口径与服务端 query 一致：闭区间，nil 表示该侧不限）
  func contains(activityDate: Int) -> Bool {
    let bounds = dateBounds
    if let start = bounds.start, activityDate < start { return false }
    if let end = bounds.end, activityDate > end { return false }
    return true
  }

  /// 对应的 Trends 周期；`.all` 无对应周期
  private var trendsPeriod: TrendsPeriod? {
    switch self {
    case .week: return .week
    case .month: return .month
    case .year: return .year
    case .all: return nil
    }
  }
}
