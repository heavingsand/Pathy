//
//  TransactionListenerTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit
import IAPKitTesting

@Suite("交易监听")
@MainActor
struct TransactionListenerTests {

    @Test("退款：注入撤销事件后回收权益并回调 revoked")
    func refundRevokesEntitlement() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        let transaction = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(delegate: spy, client: mock)

        _ = try await store.purchase(productID: "com.test.premium")
        #expect(store.checkEntitled(to: "com.test.premium"))

        // App Store 退款：同 id、revocationDate 非空的交易经 updates 重投
        await waitForListener(mock)
        await mock.emitTransactionUpdate(.verified(TransactionFixtures.revoked(base: transaction)))

        let revoked = await eventually { await spy.count(of: .revoked(1)) == 1 }
        #expect(revoked)
        let entitlementRemoved = await eventually { !store.checkEntitled(to: "com.test.premium") }
        #expect(entitlementRemoved)
    }

    @Test("Ask to Buy 批准：pending 后经 updates 走完整管线")
    func askToBuyApprovalRunsFullPipeline() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await mock.stubPurchaseResult(.pending)
        let store = makeStore(delegate: spy, client: mock)

        let outcome = try await store.purchase(productID: "com.test.premium")
        guard case .pending = outcome else {
            Issue.record("Expected .pending, got \(outcome)")
            return
        }

        // 家长批准后，交易经 Transaction.updates 送达
        await waitForListener(mock)
        let transaction = TransactionFixtures.nonConsumable(id: 5, productID: "com.test.premium")
        await mock.emitTransactionUpdate(.verified(transaction))

        let finished = await eventually { await mock.finishedTransactionIDs == [5] }
        #expect(finished)
        #expect(store.checkEntitled(to: "com.test.premium"))
        #expect(await spy.events == [.confirm(5), .granted(5)])
    }

    @Test("双重投递：同一交易只处理一次")
    func duplicateEmissionIsProcessedOnce() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        let store = makeStore(delegate: spy, client: mock)
        let transaction = TransactionFixtures.nonConsumable(id: 3, productID: "com.test.premium")

        await waitForListener(mock)
        await mock.emitTransactionUpdate(.verified(transaction))
        await mock.emitTransactionUpdate(.verified(transaction))

        let processed = await eventually { await mock.finishedTransactionIDs.count >= 1 }
        #expect(processed)
        // 等待第二次投递被去重丢弃
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(await mock.finishedTransactionIDs == [3])
        #expect(await spy.count(of: .granted(3)) == 1)
        #expect(store.checkEntitled(to: "com.test.premium"))
    }

    @Test("验证失败事件：上报 delegate；配置开启时 finish 清队列")
    func unverifiedEmissionIsReportedAndOptionallyFinished() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        let store = makeStore(finishesUnverifiedTransactions: true, delegate: spy, client: mock)
        _ = store

        await waitForListener(mock)
        await mock.emitTransactionUpdate(.unverified(transactionID: 8, message: "tampered"))

        let reported = await eventually { await spy.count(of: .verificationFailure(8)) == 1 }
        #expect(reported)
        let finished = await eventually { await mock.finishedTransactionIDs == [8] }
        #expect(finished)
    }

    @Test("启动补扫：上次未 finish 的交易在 loadsOnInit 时走完管线")
    func bootstrapProcessesUnfinishedTransactions() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        let transaction = TransactionFixtures.nonConsumable(id: 11, productID: "com.test.premium")
        await mock.stubUnfinishedTransactions([.verified(transaction)])
        let store = makeStore(loadsOnInit: true, delegate: spy, client: mock)

        let finished = await eventually { await mock.finishedTransactionIDs == [11] }
        #expect(finished)
        let entitled = await eventually { store.checkEntitled(to: "com.test.premium") }
        #expect(entitled)
    }
}
