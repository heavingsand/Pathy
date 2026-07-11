//
//  ActivityAPI.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import Foundation
import BUDNetworking

// MARK: - ActivityAPI

enum ActivityAPI {
    /// 创建活动，activityId 由服务端生成并返回
    case create(ActivityCreateReq)
    /// 删除自己的活动
    case delete(activityId: String)
    /// 按天拉取活动列表（activityDate 为用户时区当天 0 点 unix 秒，服务端精确匹配）
    case list(activityDate: Int)
    /// 按 activityId 拉取单条活动详情（含完整轨迹），只能读取自己的活动
    case detail(activityId: String)
}

extension ActivityAPI: Request {
    var path: String? {
        switch self {
        case .create: return "/activity/create"
        case .delete: return "/activity/delete"
        case .list: return "/activity/list"
        case .detail(let activityId): return "/activity/\(activityId)"
        }
    }

    var method: RestAPI.Verb {
        switch self {
        case .create, .delete: return .post
        case .list, .detail: return .get
        }
    }

    var body: RequestBody? {
        switch self {
        case .create(let req): return .codable(req)
        case .delete(let activityId): return .codable(ActivityDeleteReq(activityId: activityId))
        case .list(let activityDate): return .params(["activityDate": "\(activityDate)"])
        case .detail: return .plain
        }
    }
}

// MARK: - Models

struct ActivityCreateReq: Codable, Sendable {
    let title: String
    let notes: String
    let activityDate: Int
    let duration: Double
    let distance: Double
    let trackImageURL: String
    let trackDataJSON: String
}

struct ActivityDeleteReq: Codable, Sendable {
    let activityId: String
}

/// 创建响应与列表项共用同一结构；服务端已精简，不再下发
/// activityDate / createTime / trackDataJSON（完整轨迹走详情接口）
struct Activity: Codable, Sendable {
    let activityId: String
    let title: String
    let notes: String
    let duration: Double
    let distance: Double
    let trackImageURL: String
}

/// 详情响应（列表字段 + 完整轨迹），亦作为详情页的输入模型
struct ActivityDetail: Codable, Sendable {
    let activityId: String
    let title: String
    let notes: String
    let duration: Double
    let distance: Double
    let trackImageURL: String
    let trackDataJSON: String
}

struct ActivityListRes: Codable, Sendable {
    /// 当天无活动时服务端可能返回 null（而非文档承诺的空数组），声明为可选做解码容错
    let activities: [Activity]?
}
