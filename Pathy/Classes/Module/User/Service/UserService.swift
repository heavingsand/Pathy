//
//  UserService.swift
//  Pathy
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import BUDNetworking
import Defaults

enum UserService {

    /// 匿名登录：成功后写入 Defaults[.user]
    static func login() async throws -> User {
        let res: LoginRes = try await UserAPI.login(deviceId: DeviceService.deviceId).perform()
        let user = User(id: res.uid, token: res.token)
        Defaults[.user] = user
        return user
    }

    /// 获取当前登录用户信息
    static func fetchUserInfo() async throws -> UserInfoRes {
        try await UserAPI.info.perform()
    }
}
