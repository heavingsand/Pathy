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
        await AnalyticService.shared.login(uid: user.id)
        return user
    }

    /// 获取当前登录用户信息：成功写缓存，网络失败降级读缓存
    static func fetchUserInfo() async throws -> UserInfoRes {
        do {
            let res: UserInfoRes = try await UserAPI.info.perform()
            await FileCache.default.save(data: res, for: FileCacheKey.userInfo)
            return res
        } catch {
            return try await FileCache.default.load(for: FileCacheKey.userInfo)
        }
    }

    /// 更新速度单位：本地立即生效并广播，再上报服务端；上报失败 toast 提示
    static func updateSpeedUnit(_ unit: SpeedUnit) async {
        Defaults[.user]?.speedUnit = unit
        NotificationCenter.default.post(name: .speedUnitDidChange, object: nil)
        do {
            try await UserAPI.update(speedUnit: unit).perform()
        } catch {
            HUD.showError("Failed to update. Please try again.")
        }
    }
}

extension Notification.Name {
    /// 用户速度单位变更（全 App 速度/距离/海拔展示需刷新）
    static let speedUnitDidChange = Notification.Name("speedUnitDidChange")
}
