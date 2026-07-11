//
//  ConsumableRecordTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit
import IAPKitTesting

@Suite("消耗型发放")
@MainActor
struct ConsumableRecordTests {

    @Test("首次购买：发放→记账→finish")
    func firstPurchaseDeliversRecordsAndFinishes() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        let records = InMemoryConsumableRecordStore()
        let transaction = TransactionFixtures.consumable(id: 10, productID: "com.test.coins100", quantity: 2)
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(delegate: spy, client: mock, recordStore: records)

        let outcome = try await store.purchase(
            productID: "com.test.coins100",
            options: PurchaseOptions(quantity: 2)
        )

        guard case .success = outcome else {
            Issue.record("Expected .success, got \(outcome)")
            return
        }
        #expect(await spy.events == [.confirm(10), .delivered(10)])
        #expect(await mock.finishedTransactionIDs == [10])
        let saved = await records.allRecords()
        #expect(saved.map(\.transactionID) == [10])
        #expect(saved.first?.quantity == 2)
        // 消耗型不进入权益快照
        #expect(store.entitlements.entitlements.isEmpty)
    }

    @Test("重投跳发放：账本已记录的交易直接 finish（模拟崩溃后重启）")
    func redeliveryOfRecordedTransactionSkipsDelivery() async throws {
        let records = InMemoryConsumableRecordStore()
        let transaction = TransactionFixtures.consumable(id: 10, productID: "com.test.coins100")
        try await records.save(ConsumableRecord(transaction: transaction))

        // 新进程：新 store + 新 mock，同一账本；交易因上次未 finish 被重投
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        let store = makeStore(delegate: spy, client: mock, recordStore: records)
        _ = store

        await waitForListener(mock)
        await mock.emitTransactionUpdate(.verified(transaction))

        let finished = await eventually { await mock.finishedTransactionIDs == [10] }
        #expect(finished)
        #expect(await spy.deliverAttempts == 0)
        #expect(await records.allRecords().count == 1)
    }

    @Test("发放失败：不 finish、不记账，抛 consumableDeliveryFailed")
    func deliveryFailureLeavesTransactionUnfinished() async {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await spy.setDeliverError(TestError())
        let records = InMemoryConsumableRecordStore()
        let transaction = TransactionFixtures.consumable(id: 10)
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(delegate: spy, client: mock, recordStore: records)

        do {
            _ = try await store.purchase(productID: "com.test.coins100")
            Issue.record("Expected purchase to throw")
        } catch let error as IAPError {
            guard case .consumableDeliveryFailed = error else {
                Issue.record("Expected .consumableDeliveryFailed, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected IAPError, got \(error)")
        }

        #expect(await mock.finishedTransactionIDs.isEmpty)
        #expect(await records.allRecords().isEmpty)
        #expect(await spy.deliverAttempts == 1)
    }

    @Test("UserDefaults 账本：读写、幂等去重、清空")
    func userDefaultsStoreRoundtrip() async throws {
        let suiteName = "IAPKitTests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        guard let userDefaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Failed to create UserDefaults suite")
            return
        }
        let store = UserDefaultsConsumableRecordStore(userDefaults: userDefaults)

        let record = ConsumableRecord(transactionID: 42, productID: "com.test.coins100", quantity: 1, purchaseDate: Date())
        try await store.save(record)
        try await store.save(record)  // 幂等：重复保存不产生重复记录

        #expect(await store.checkRecorded(transactionID: 42))
        #expect(await !store.checkRecorded(transactionID: 43))
        #expect(await store.allRecords().count == 1)

        await store.deleteAllRecords()
        #expect(await store.allRecords().isEmpty)
        #expect(await !store.checkRecorded(transactionID: 42))
    }
}
