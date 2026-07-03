//
//  LiveStoreKitIntegrationTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit
#if canImport(StoreKitTest)
import StoreKitTest

/// LiveStoreKitClient 的集成测试。
///
/// - StoreKit 测试环境是进程级全局状态，必须 `.serialized` 串行执行，
///   并且所有用例集中在本套件，避免多个 SKTestSession 并行互相踩踏。
/// - 购买类用例用 `SKTestSession.buyProduct(identifier:)` 模拟外部购买
///   （测试进程没有 UI scene，走不了 `Product.purchase()` 支付面板），
///   交易经 `Transaction.unfinished` / `currentEntitlements` 送达。
/// - 购买模拟本身也要求宿主 App 进程（无宿主抛 `StoreKitError.unknown`），
///   因此额外由 `IAPKIT_INTEGRATION_HOST` 门控，需在宿主 App 测试 target 中运行。
@Suite("Live StoreKit 集成", .serialized, .enabled(if: IntegrationEnvironment.isEnabled))
@MainActor
struct LiveStoreKitIntegrationTests {

    @Test("四类商品全部加载且类型映射正确")
    func fetchProductsMapsAllTypes() async throws {
        let session = try makeTestSession()
        defer { session.clearTransactions() }

        let client = LiveStoreKitClient()
        let products = try await client.fetchProducts(for: IntegrationEnvironment.productIdentifiers)

        #expect(products.count == IntegrationEnvironment.productIdentifiers.count)

        let byID = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })
        #expect(byID["com.iapkit.test.coins100"]?.type == .consumable)
        #expect(byID["com.iapkit.test.premium"]?.type == .nonConsumable)
        #expect(byID["com.iapkit.test.pro.monthly"]?.type == .autoRenewable)
        #expect(byID["com.iapkit.test.seasonpass"]?.type == .nonRenewing)

        // 订阅元信息
        let monthly = try #require(byID["com.iapkit.test.pro.monthly"])
        let metadata = try #require(monthly.subscription)
        #expect(metadata.periodUnit == .month)
        #expect(metadata.periodValue == 1)
        let yearly = try #require(byID["com.iapkit.test.pro.yearly"])
        #expect(yearly.subscription?.periodUnit == .year)
        #expect(monthly.subscription?.groupID == yearly.subscription?.groupID)

        // 基础字段
        #expect(byID["com.iapkit.test.premium"]?.price == 9.99)
        #expect(byID["com.iapkit.test.premium"]?.displayName.isEmpty == false)
        #expect(byID["com.iapkit.test.premium"]?.underlying != nil)
    }

    @Test("外部购买：verified 映射完整 → finish → 进入 currentEntitlements",
          .enabled(if: IntegrationEnvironment.supportsPurchaseSimulation))
    func externalPurchaseGrantsEntitlement() async throws {
        // SKTestSession.buyProduct(identifier:) 为 iOS 17+
        guard #available(iOS 17.0, macOS 14.0, *) else { return }
        let session = try makeTestSession()
        defer { session.clearTransactions() }

        let client = LiveStoreKitClient()
        _ = try await client.fetchProducts(for: IntegrationEnvironment.productIdentifiers)

        try await session.buyProduct(identifier: "com.iapkit.test.premium")

        // 交易出现在未完成队列
        var pending: IAPTransaction?
        let delivered = await pollUntil {
            let unfinished = await client.fetchUnfinishedTransactions()
            pending = unfinished.compactMap { update -> IAPTransaction? in
                guard case .verified(let transaction) = update else { return nil }
                return transaction.productID == "com.iapkit.test.premium" ? transaction : nil
            }.first
            return pending != nil
        }
        #expect(delivered)
        let transaction = try #require(pending)

        // 映射字段完整
        #expect(transaction.productType == .nonConsumable)
        #expect(!transaction.jwsRepresentation.isEmpty)
        #expect(transaction.revocationDate == nil)
        #expect(transaction.quantity == 1)

        await client.finishTransaction(id: transaction.id)

        let entitlements = await client.fetchCurrentEntitlements()
        let entitledIDs = entitlements.compactMap { update -> String? in
            guard case .verified(let entitled) = update, entitled.revocationDate == nil else { return nil }
            return entitled.productID
        }
        #expect(entitledIDs.contains("com.iapkit.test.premium"))
    }

    @Test("退款：refundTransaction 后 currentEntitlements 不再包含该商品",
          .enabled(if: IntegrationEnvironment.supportsPurchaseSimulation))
    func refundRemovesEntitlement() async throws {
        guard #available(iOS 17.0, macOS 14.0, *) else { return }
        let session = try makeTestSession()
        defer { session.clearTransactions() }

        let client = LiveStoreKitClient()
        _ = try await client.fetchProducts(for: IntegrationEnvironment.productIdentifiers)

        try await session.buyProduct(identifier: "com.iapkit.test.premium")

        var purchasedID: UInt64?
        let purchased = await pollUntil {
            let entitlements = await client.fetchCurrentEntitlements()
            purchasedID = entitlements.compactMap { update -> UInt64? in
                guard case .verified(let transaction) = update,
                      transaction.productID == "com.iapkit.test.premium" else { return nil }
                return transaction.id
            }.first
            return purchasedID != nil
        }
        #expect(purchased)
        let transactionID = try #require(purchasedID)
        await client.finishTransaction(id: transactionID)

        try session.refundTransaction(identifier: UInt(transactionID))

        let revoked = await pollUntil {
            let entitlements = await client.fetchCurrentEntitlements()
            return !entitlements.contains { update in
                guard case .verified(let transaction) = update else { return false }
                return transaction.productID == "com.iapkit.test.premium" && transaction.revocationDate == nil
            }
        }
        #expect(revoked)
    }

    @Test("订阅后组状态为 subscribed 且续期信息完整",
          .enabled(if: IntegrationEnvironment.supportsPurchaseSimulation))
    func subscribeReportsSubscribedState() async throws {
        guard #available(iOS 17.0, macOS 14.0, *) else { return }
        let session = try makeTestSession()
        defer { session.clearTransactions() }

        let client = LiveStoreKitClient()
        let products = try await client.fetchProducts(for: IntegrationEnvironment.productIdentifiers)
        let monthly = try #require(products.first { $0.id == "com.iapkit.test.pro.monthly" })
        let groupID = try #require(monthly.subscription?.groupID)

        try await session.buyProduct(identifier: monthly.id)

        // 订阅交易送达且字段完整
        var subscriptionTransaction: IAPTransaction?
        let delivered = await pollUntil {
            let entitlements = await client.fetchCurrentEntitlements()
            subscriptionTransaction = entitlements.compactMap { update -> IAPTransaction? in
                guard case .verified(let transaction) = update else { return nil }
                return transaction.productID == monthly.id ? transaction : nil
            }.first
            return subscriptionTransaction != nil
        }
        #expect(delivered)
        let transaction = try #require(subscriptionTransaction)
        #expect(transaction.productType == .autoRenewable)
        #expect(transaction.subscriptionGroupID == groupID)
        #expect(transaction.expirationDate != nil)
        await client.finishTransaction(id: transaction.id)

        // 组状态查询
        let statuses = try await client.fetchSubscriptionStatuses(for: groupID)
        let current = try #require(statuses.first)
        #expect(current.state == .subscribed)
        #expect(current.productID == monthly.id)
        #expect(current.willAutoRenew)
        #expect(current.renewalDate != nil)
    }
}
#endif
