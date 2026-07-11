//
//  IntegrationTestSupport.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
#if canImport(StoreKitTest)
import StoreKitTest
#endif

/// 集成测试依赖 StoreKitTest 运行时环境（Xcode / xcodebuild + 模拟器），
/// 纯 `swift test` 下默认跳过。运行方式：
/// `TEST_RUNNER_IAPKIT_INTEGRATION=1 xcodebuild test -scheme IAPKit-Package -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:IAPKitIntegrationTests`
enum IntegrationEnvironment {

    static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["IAPKIT_INTEGRATION"] == "1"
    }

    /// 购买模拟（`SKTestSession.buyProduct` / `Product.purchase`）要求测试运行在
    /// 宿主 App 进程中；无宿主的 SPM 测试 bundle 会抛 `StoreKitError.unknown`。
    /// 在宿主 App 的测试 target 中运行时额外设置 `IAPKIT_INTEGRATION_HOST=1` 开启。
    static var supportsPurchaseSimulation: Bool {
        ProcessInfo.processInfo.environment["IAPKIT_INTEGRATION_HOST"] == "1"
    }

    static let productIdentifiers = [
        "com.iapkit.test.coins100",
        "com.iapkit.test.premium",
        "com.iapkit.test.pro.monthly",
        "com.iapkit.test.pro.yearly",
        "com.iapkit.test.seasonpass",
    ]
}

#if canImport(StoreKitTest)
@MainActor
func makeTestSession() throws -> SKTestSession {
    let url = try #require(Bundle.module.url(forResource: "IAPKitTest", withExtension: "storekit"))
    let session = try SKTestSession(contentsOf: url)
    session.disableDialogs = true
    session.clearTransactions()
    return session
}
#endif

/// 轮询等待条件成立（StoreKit 测试事件传播存在延迟）。
func pollUntil(
    timeout: TimeInterval = 10,
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () async -> Bool
) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if await condition() {
            return true
        }
        try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return await condition()
}
