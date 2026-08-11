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
    /// 按天拉取活动列表（activityDate 为目标日内任意时刻的 unix 秒，
    /// 服务端结合 timeZone 请求头归一化为该时区日历日过滤）
    case list(activityDate: Int)
    /// 按 activityId 拉取单条活动详情（含完整轨迹），只能读取自己的活动
    case detail(activityId: String)
    /// 按 activityId 拉取单条活动轨迹（原样透传存储内容，未上传时 trackDataJSON 为空串），
    /// 只能读取自己的活动
    case track(activityId: String)
    /// 按日期范围拉取活动趋势（startDate/endDate 为对应日内任意时刻的 unix 秒，
    /// 服务端结合 timeZone 请求头归一化为日历日，闭区间含两端整天）
    case trends(startDate: Int, endDate: Int)
    /// 拉取当前用户数据充足的活动轨迹（服务端已按口径过滤，按开始时间倒序）；
    /// startDate/endDate 为对应日内任意时刻的 unix 秒，闭区间，任一为 nil 表示该侧不限
    case tracks(startDate: Int?, endDate: Int?)
    /// 游标分页拉取当前用户的有效活动（服务端已按数据充足口径过滤，按开始时间倒序，
    /// 每页最多 10 条）；首页 cursor 传 nil，下一页原样回传上一页响应的 nextCursor
    case page(cursor: String?)
}

extension ActivityAPI: Request {
    var path: String? {
        switch self {
        case .create: return "/activity/v2/create"
        case .delete: return "/activity/delete"
        case .list: return "/activity/v2/list"
        case .detail(let activityId): return "/activity/\(activityId)"
        case .track(let activityId): return "/activity/\(activityId)/track"
        case .trends: return "/activity/v2/trends"
        case .tracks: return "/activity/v2/tracks"
        case .page: return "/activity/v2/page"
        }
    }

    var method: RestAPI.Verb {
        switch self {
        case .create, .delete: return .post
        case .list, .detail, .track, .trends, .tracks, .page: return .get
        }
    }

    var body: RequestBody? {
        switch self {
        case .create(let req): return .codable(req)
        case .delete(let activityId): return .codable(ActivityDeleteReq(activityId: activityId))
        case .list(let activityDate): return .params(["activityDate": "\(activityDate)"])
        case .detail, .track: return .plain
        case .trends(let startDate, let endDate):
            return .params(["startDate": "\(startDate)", "endDate": "\(endDate)"])
        case .tracks(let startDate, let endDate):
            // 两端均省略表示不限范围，此时不带任何 query
            var params: [String: String] = [:]
            if let startDate { params["startDate"] = "\(startDate)" }
            if let endDate { params["endDate"] = "\(endDate)" }
            return params.isEmpty ? .plain : .params(params)
        case .page(let cursor):
            // 游标对客户端不透明，原样回传；首页不带 query
            guard let cursor else { return .plain }
            return .params(["cursor": cursor])
        }
    }

    /// 趋势/分页/轨迹（视频渲染后台拉取）由调用方自身承担加载态，不弹全局 HUD
    var plugins: [any RestAPIPlugin] {
        let apiPlugin: PathyAPIPlugin
        switch self {
        case .trends, .tracks, .track, .page: apiPlugin = PathyAPIPlugin(showsHUD: false)
        default: apiPlugin = PathyAPIPlugin()
        }
        #if DEBUG
        return [apiPlugin, RestAPIDebugLogger()]
        #else
        return [apiPlugin]
        #endif
    }
}

// MARK: - Models

struct ActivityCreateReq: Codable, Sendable {
    let title: String
    let notes: String
    /// 活动开始时间 unix 秒，必填
    let startTime: Int
    /// 活动结束时间 unix 秒（用户结束记录的时刻），必填；duration 是运动时长，
    /// 有暂停时会小于 endTime - startTime，两者独立、服务端不做一致性校验
    let endTime: Int
    let duration: Double
    let distance: Double
    let trackImageURL: String
    let trackDataJSON: String
    /// 起点坐标 [经度, 纬度]（Mapbox 顺序）；与 endCoordinate 必须成对提供才被服务端采用，
    /// 用于反查起终点地名；nil 时不编码该键，服务端降级解析 trackDataJSON 首尾采样点
    let startCoordinate: [Double]?
    /// 终点坐标 [经度, 纬度]；同 startCoordinate
    let endCoordinate: [Double]?
}

struct ActivityDeleteReq: Codable, Sendable {
    let activityId: String
}

/// 创建响应与列表项共用同一结构；服务端不下发
/// createTime / trackDataJSON（完整轨迹走详情接口）
struct Activity: Codable, Sendable {
    let activityId: String
    let title: String
    let notes: String
    /// 活动开始时间 unix 秒（创建/列表响应均回传）
    let startTime: Int?
    /// startTime 所在 UTC 日 0 点 unix 秒（仅存储语义，与客户端本地日 key 不同，
    /// 勿直接用作按天缓存 key）；仅创建响应回传，列表项为 nil
    let activityDate: Int?
    let duration: Double
    let distance: Double
    let trackImageURL: String
}

/// 详情响应（列表字段 + 完整轨迹），亦作为详情页的输入模型
struct ActivityDetail: Codable, Sendable {
    let activityId: String
    let title: String
    let notes: String
    /// 活动开始时间 unix 秒
    let startTime: Int?
    let duration: Double
    let distance: Double
    let trackImageURL: String
    let trackDataJSON: String
}

/// 单条活动轨迹响应（GET /activity/:activityId/track）
struct ActivityTrackRes: Codable, Sendable {
    /// 活动 ID
    let id: String
    /// 轨迹坐标点 JSON（原样透传存储内容，未上传轨迹时为空串）
    let trackDataJSON: String
}

struct ActivityListRes: Codable, Sendable {
    /// 当天无活动时服务端可能返回 null（而非文档承诺的空数组），声明为可选做解码容错
    let activities: [Activity]?
}

/// 趋势接口返回的单条活动（同一天多条逐条返回，不做汇总；无活动的日期不补零）
struct TrendActivity: Codable, Sendable {
    /// 用户时区当天 0 点 unix 秒
    let activityDate: Int
    /// 米
    let distance: Double
    /// 秒
    let duration: Double
}

struct ActivityTrendsRes: Codable, Sendable {
    /// 与列表接口一致，声明为可选做解码容错
    let activities: [TrendActivity]?
}

/// 全部有效轨迹接口返回的单条活动（服务端已过滤数据充足者）
struct ActivityTrack: Codable, Sendable {
    /// 活动 id（后端字段名为 id）
    let activityId: String
    /// JSON 编码的 [[TrackPoint]]（外层为暂停切分的分段），解码用 ActivityService.decodeTrackDataJSON
    let trackDataJSON: String

    enum CodingKeys: String, CodingKey {
        case activityId = "id"
        case trackDataJSON
    }
}

struct ActivityTracksRes: Codable, Sendable {
    /// 无有效轨迹时服务端可能返回 null，声明为可选做解码容错
    let activities: [ActivityTrack]?
}

/// 分页接口返回的单条有效活动
struct PagedActivity: Codable, Sendable {
    /// 活动 id
    let id: String
    /// 开始时间 unix 秒
    let startTime: Int?
    /// 结束时间 unix 秒
    let endTime: Int?
    /// 起点地名；创建时反查失败为空串（服务端读取时会自动重试反查）
    let startPlace: String?
    /// 终点地名；同 startPlace
    let endPlace: String?
}

struct ActivityPageRes: Codable, Sendable {
    /// 采样点校验在服务层过滤，单页可能不足 10 条（极端情况 0 条且 hasMore=true）
    let activities: [PagedActivity]?
    /// 下一页游标，空串表示没有下一页
    let nextCursor: String?
    /// 续页信号以此为准（而非本页条数）
    let hasMore: Bool?
}
