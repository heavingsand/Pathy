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
}

extension UserAPI: Request {
    var path: String? {
        switch self {
        case .login: return "/login"
        case .info: return "/user/info"
        }
    }

    var method: RestAPI.Verb {
        switch self {
        case .login: return .post
        case .info: return .get
        }
    }

    var body: RequestBody? {
        switch self {
        case .login(let deviceId, let vehicleType, let speedUnit):
            return .codable(LoginReq(deviceId: deviceId, vehicleType: vehicleType, speedUnit: speedUnit))
        case .info: return .plain
        }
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

struct UserInfoRes: Codable, Sendable {
    let uid: String
    let deviceId: String
    let platform: String
    let vehicleType: VehicleType?
    let speedUnit: SpeedUnit?
    let createTime: Int
}
