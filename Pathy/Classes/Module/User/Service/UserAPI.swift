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
    case login(deviceId: String)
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
        case .login(let deviceId): return .codable(LoginReq(deviceId: deviceId))
        case .info: return .plain
        }
    }
}

// MARK: - Models

struct LoginReq: Codable, Sendable {
    let deviceId: String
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
    let createTime: Int
}
