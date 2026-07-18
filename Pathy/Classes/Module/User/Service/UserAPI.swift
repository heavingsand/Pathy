//
//  UserAPI.swift
//  Pathy
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import BUDNetworking

// MARK: - UserAPI

enum UserAPI {
    /// 匿名登录：首次调用自动注册（newUser=true），同一 deviceId 重复调用幂等返回同一账号
    /// vehicleType / speedUnit 传了就写入/覆盖，不传则不动
    case login(deviceId: String, vehicleType: VehicleType?, speedUnit: SpeedUnit?)
    /// 获取当前登录用户信息
    case info
    /// 更新当前用户的速度单位
    case update(speedUnit: SpeedUnit)
}

extension UserAPI: Request {
    var path: String? {
        switch self {
        case .login: return "/login"
        case .info: return "/user/info"
        case .update: return "/user/update"
        }
    }

    var method: RestAPI.Verb {
        switch self {
        case .login, .update: return .post
        case .info: return .get
        }
    }

    var body: RequestBody? {
        switch self {
        case .login(let deviceId, let vehicleType, let speedUnit):
            return .codable(LoginReq(deviceId: deviceId, vehicleType: vehicleType, speedUnit: speedUnit))
        case .info: return .plain
        case .update(let speedUnit):
            return .codable(UserUpdateReq(speedUnit: speedUnit))
        }
    }

    /// info 是页面后台拉取、update 本地已即时生效后静默上报，均不弹全局 HUD
    var plugins: [any RestAPIPlugin] {
        let apiPlugin: PathyAPIPlugin
        switch self {
        case .info, .update: apiPlugin = PathyAPIPlugin(showsHUD: false)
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

/// 车辆类型（新手引导配置，服务端区分大小写）
enum VehicleType: String, Codable, Sendable {
    case car = "Car"
    case motorbike = "Motorbike"
}

/// 速度单位（新手引导配置）
enum SpeedUnit: String, Codable, Sendable {
    case kmh = "km/h"
    case mph = "mph"
}

struct LoginReq: Codable, Sendable {
    let deviceId: String
    let vehicleType: VehicleType?
    let speedUnit: SpeedUnit?
}

struct LoginRes: Codable, Sendable {
    let uid: String
    let token: String
    let newUser: Bool
}

struct UserUpdateReq: Codable, Sendable {
    let speedUnit: SpeedUnit
}

struct UserInfoRes: Codable, Sendable {
    let uid: String
    let deviceId: String
    let platform: String
    let vehicleType: VehicleType?
    let speedUnit: SpeedUnit?
    /// 累计活动距离，米（旧后端可能缺字段，声明为可选）
    let totalDistance: Double?
    /// 累计活动时长，秒
    let totalTime: Double?
    /// 累计活动次数
    let totalTrips: Int?
    let createTime: Int
}
