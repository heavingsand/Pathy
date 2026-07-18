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

    var rawValue: String {
        switch self {
        case .activityList(let timestamp):
            return Self.fileName("activity/list-\(timestamp)")
        case .activityTrends(let startDate, let endDate):
            return Self.fileName("activity/trends-\(startDate)-\(endDate)")
        }
    }

    private static func fileName(_ name: String) -> String {
        "\(Self.folderName)/\(name)"
    }

    static var folderName: String {
        "user"
    }
}
