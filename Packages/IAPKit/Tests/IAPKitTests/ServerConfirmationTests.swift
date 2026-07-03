//
//  ServerConfirmationTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit
import IAPKitTesting

@Suite("服务端确认")
@MainActor
struct ServerConfirmationTests {

    @Test("确认失败：不 finish、快照不变、抛 serverConfirmationFailed")
    func confirmFailureLeavesTransactionUnfinished() async {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await spy.setConfirmError(TestError())
        let transaction = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(delegate: spy, client: mock)

        do {
            _ = try await store.purchase(productID: "com.test.premium")
            Issue.record("Expected purchase to throw")
        } catch let error as IAPError {
            guard case .serverConfirmationFailed = error else {
                Issue.record("Expected .serverConfirmationFailed, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected IAPError, got \(error)")
        }

        #expect(await mock.finishedTransactionIDs.isEmpty)
        #expect(store.entitlements.entitlements.isEmpty)
        #expect(await spy.events == [.confirm(1)])
        #expect(!store.checkEntitled(to: "com.test.premium"))
    }

    @Test("重投重试：确认失败的交易经 updates 重投后成功 finish")
    func redeliveryRetriesConfirmation() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await spy.setConfirmError(TestError())
        let transaction = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(delegate: spy, client: mock)

        // 第一次购买：服务端确认失败，交易未 finish
        _ = try? await store.purchase(productID: "com.test.premium")
        #expect(await mock.finishedTransactionIDs.isEmpty)

        // 服务端恢复后，StoreKit 重投该交易（模拟 Transaction.updates）
        await spy.setConfirmError(nil)
        await waitForListener(mock)
        await mock.emitTransactionUpdate(.verified(transaction))

        let finished = await eventually { await mock.finishedTransactionIDs == [1] }
        #expect(finished)
        #expect(store.checkEntitled(to: "com.test.premium"))
        #expect(await spy.count(of: .confirm(1)) == 2)
        #expect(await spy.count(of: .granted(1)) == 1)
    }
}
