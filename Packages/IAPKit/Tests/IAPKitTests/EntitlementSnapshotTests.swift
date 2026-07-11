//
//  EntitlementSnapshotTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
@testable import IAPKit
import IAPKitTesting

@Suite("权益快照")
struct EntitlementSnapshotTests {

    @Test("构建过滤：剔除 unverified / 已撤销 / 已升级取代 / 消耗型")
    func builderFiltersInvalidUpdates() {
        let valid = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")
        let revoked = TransactionFixtures.revoked(
            base: TransactionFixtures.nonConsumable(id: 2, productID: "com.test.revoked")
        )
        let upgraded = TransactionFixtures.autoRenewable(
            id: 3, productID: "com.test.pro.monthly", isUpgraded: true
        )
        let consumable = TransactionFixtures.consumable(id: 4)
        let familyShared = TransactionFixtures.familyShared(
            base: TransactionFixtures.nonConsumable(id: 5, productID: "com.test.family")
        )

        let snapshot = EntitlementBuilder.buildSnapshot(from: [
            .verified(valid),
            .verified(revoked),
            .verified(upgraded),
            .verified(consumable),
            .unverified(transactionID: 6, message: "bad"),
            .verified(familyShared),
        ])

        #expect(snapshot.activeProductIDs == ["com.test.premium", "com.test.family"])
        let family = snapshot.entitlements.first { $0.productID == "com.test.family" }
        #expect(family?.ownershipType == .familyShared)
    }

    @Test("构建去重：同一交易 id 只产生一条权益")
    func builderDeduplicatesByTransactionID() {
        let transaction = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")

        let snapshot = EntitlementBuilder.buildSnapshot(from: [
            .verified(transaction),
            .verified(transaction),
        ])

        #expect(snapshot.entitlements.count == 1)
    }

    @Test("快照查询：checkActive 与 activeProductIDs")
    func snapshotQueries() {
        let snapshot = EntitlementSnapshot(
            entitlements: [Entitlement(transaction: TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium"))],
            updatedAt: Date()
        )

        #expect(snapshot.checkActive(productID: "com.test.premium"))
        #expect(!snapshot.checkActive(productID: "com.test.other"))
        #expect(EntitlementSnapshot.empty.entitlements.isEmpty)
    }

    @Test("多订阅者广播：每个流各自收到初始值与更新")
    @MainActor
    func multipleSubscribersEachReceiveUpdates() async throws {
        let mock = MockStoreKitClient()
        let transaction = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(client: mock)

        let collector1 = SnapshotCollector()
        let collector2 = SnapshotCollector()
        let task1 = Task {
            for await snapshot in store.entitlementUpdates() {
                await collector1.append(snapshot)
            }
        }
        let task2 = Task {
            for await snapshot in store.entitlementUpdates() {
                await collector2.append(snapshot)
            }
        }

        // 两个订阅者都先收到初始空快照
        let initialDelivered = await eventually {
            let count1 = await collector1.count
            let count2 = await collector2.count
            return count1 >= 1 && count2 >= 1
        }
        #expect(initialDelivered)
        #expect(await collector1.snapshots.first?.entitlements.isEmpty == true)

        _ = try await store.purchase(productID: "com.test.premium")

        let updateDelivered = await eventually {
            let count1 = await collector1.count
            let count2 = await collector2.count
            return count1 >= 2 && count2 >= 2
        }
        #expect(updateDelivered)
        #expect(await collector1.snapshots.last?.checkActive(productID: "com.test.premium") == true)
        #expect(await collector2.snapshots.last?.checkActive(productID: "com.test.premium") == true)

        task1.cancel()
        task2.cancel()
    }
}

actor SnapshotCollector {

    private(set) var snapshots: [EntitlementSnapshot] = []

    var count: Int { snapshots.count }

    func append(_ snapshot: EntitlementSnapshot) {
        snapshots.append(snapshot)
    }
}
