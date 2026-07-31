//
//  FileCacheKey.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import Foundation

// MARK: - FileCacheKey

/// 文件缓存 key，各模块的缓存 key 统一集中在这里管理
nonisolated enum FileCacheKey: RawRepresentable {
    /// 不允许通过字符串初始化一个 `CacheKey`
    init?(rawValue: String) {
        return nil
    }

    /// 某天的活动列表（关联值为该天用户时区 0 点 unix 秒）
    case activityList(timestamp: Int)

    /// 某日期范围的活动趋势（关联值为范围两端用户时区 0 点 unix 秒）
    case activityTrends(startDate: Int, endDate: Int)

    /// 单条活动详情（关联值为 activityId）
    case activityDetail(activityId: String)

    /// 某日期范围的有效轨迹（Map 页个人热力）；关联值为范围两端用户时区 0 点 unix 秒，
    /// nil 表示该侧不限（每个档位一份缓存，离线切档仍可读到）
    case activityTracks(startDate: Int?, endDate: Int?)

    /// 当前用户信息（含生涯累计统计）
    case userInfo

    var rawValue: String {
        switch self {
        case .activityList(let timestamp):
            return Self.fileName("activity/list-\(timestamp)")
        case .activityTrends(let startDate, let endDate):
            return Self.fileName("activity/trends-\(startDate)-\(endDate)")
        case .activityDetail(let activityId):
            return Self.fileName("activity/detail-\(activityId)")
        case .activityTracks(let startDate, let endDate):
            let start = startDate.map(String.init) ?? "min"
            let end = endDate.map(String.init) ?? "max"
            return Self.fileName("activity/tracks-\(start)-\(end)")
        case .userInfo:
            return Self.fileName("info")
        }
    }

    private static func fileName(_ name: String) -> String {
        "\(Self.folderName)/\(name)"
    }

    static var folderName: String {
        "user"
    }
}
