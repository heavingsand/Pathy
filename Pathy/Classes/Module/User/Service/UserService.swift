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
    /// - Note: vehicleType / speedUnit 传了就写入/覆盖服务端配置，不传则不动
    static func login(vehicleType: VehicleType? = nil, speedUnit: SpeedUnit? = nil) async throws -> User {
        let res: LoginRes = try await UserAPI.login(
            deviceId: DeviceService.deviceId,
            vehicleType: vehicleType,
            speedUnit: speedUnit
        ).perform()
        var user = User(id: res.uid, token: res.token)
        // 镜像服务端落库结果：传了用传的；新用户未传时服务端落默认值（Car / km/h）；
        // 老用户未传时服务端不动，保留本地已知值
        user.vehicleType = vehicleType ?? (res.newUser ? .car : Defaults[.user]?.vehicleType)
        user.speedUnit = speedUnit ?? (res.newUser ? .kmh : Defaults[.user]?.speedUnit)
        Defaults[.user] = user
        return user
    }

    /// 获取当前登录用户信息
    static func fetchUserInfo() async throws -> UserInfoRes {
        try await UserAPI.info.perform()
    }
}
