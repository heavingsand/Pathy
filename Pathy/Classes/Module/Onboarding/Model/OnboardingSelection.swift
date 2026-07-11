//
//  OnboardingSelection.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import Foundation

/// 引导期间用户选择的配置（引用类型，各步骤页共享），step8 登录时上报服务端
final class OnboardingSelection {
	var vehicleType: VehicleType = .car
	var speedUnit: SpeedUnit = .kmh
}
