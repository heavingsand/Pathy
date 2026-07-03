//
//  SubscriptionStatusTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit
import IAPKitTesting

@Suite("订阅状态")
@MainActor
struct SubscriptionStatusTests {

    private static let groupID = "pro"

    @Test("查询：返回打桩的组状态")
    func fetchReturnsStubbedStatuses() async throws {
        let mock = MockStoreKitClient()
        let status = SubscriptionStatusSnapshot(
            groupID: Self.groupID,
            state: .subscribed,
            productID: "com.test.pro.monthly",
            willAutoRenew: true
        )
        await mock.stubSubscriptionStatuses([status], for: Self.groupID)
        let store = makeStore(client: mock)

        let statuses = try await store.fetchSubscriptionStatuses(groupID: Self.groupID)

        #expect(statuses == [status])
    }

    @Test("查询失败：包装为 subscriptionStatusFetchFailed")
    func fetchErrorIsWrapped() async {
        let mock = MockStoreKitClient()
        await mock.stubSubscriptionStatusError(TestError())
        let store = makeStore(client: mock)

        do {
            _ = try await store.fetchSubscriptionStatuses(groupID: Self.groupID)
            Issue.record("Expected fetch to throw")
        } catch let error as IAPError {
            guard case .subscriptionStatusFetchFailed = error else {
                Issue.record("Expected .subscriptionStatusFetchFailed, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected IAPError, got \(error)")
        }
    }

    @Test("状态流：订阅即收当前值，该组交易触发重查推送")
    func statusStreamYieldsInitialValueAndUpdates() async throws {
        let mock = MockStoreKitClient()
        let status = SubscriptionStatusSnapshot(
            groupID: Self.groupID,
            state: .subscribed,
            productID: "com.test.pro.monthly",
            willAutoRenew: true
        )
        await mock.stubSubscriptionStatuses([status], for: Self.groupID)
        let transaction = TransactionFixtures.autoRenewable(
            id: 20, productID: "com.test.pro.monthly", groupID: Self.groupID
        )
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(client: mock)

        let collector = StatusCollector()
        let task = Task {
            for await statuses in store.subscriptionStatusUpdates(groupID: Self.groupID) {
                await collector.append(statuses)
            }
        }

        let initialDelivered = await eventually { await collector.count >= 1 }
        #expect(initialDelivered)
        #expect(await collector.batches.first == [status])

        // 该订阅组的交易走完管线后触发状态重查推送
        _ = try await store.purchase(productID: "com.test.pro.monthly")

        let updateDelivered = await eventually { await collector.count >= 2 }
        #expect(updateDelivered)

        task.cancel()
    }
}

actor StatusCollector {

    private(set) var batches: [[SubscriptionStatusSnapshot]] = []

    var count: Int { batches.count }

    func append(_ statuses: [SubscriptionStatusSnapshot]) {
        batches.append(statuses)
    }
}
