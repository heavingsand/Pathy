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
}

extension ActivityAPI: Request {
    var path: String? {
        switch self {
        case .create: return "/activity/create"
        case .delete: return "/activity/delete"
        case .list: return "/activity/list"
        }
    }

    var method: RestAPI.Verb {
        switch self {
        case .create, .delete: return .post
        case .list: return .get
        }
    }

    var body: RequestBody? {
        switch self {
        case .create(let req): return .codable(req)
        case .delete(let activityId): return .codable(ActivityDeleteReq(activityId: activityId))
        case .list(let activityDate): return .params(["activityDate": "\(activityDate)"])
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
    let averageSpeed: Double
    let trackImageURL: String
    let trackDataJSON: String
}

struct ActivityDeleteReq: Codable, Sendable {
    let activityId: String
}

/// 创建响应与列表项共用同一结构（字段完全一致）
struct Activity: Codable, Sendable {
    let activityId: String
    let title: String
    let notes: String
    let activityDate: Int
    let duration: Double
    let distance: Double
    let averageSpeed: Double
    let trackImageURL: String
    let trackDataJSON: String
    let createTime: Int
}

struct ActivityListRes: Codable, Sendable {
    let activities: [Activity]
}
