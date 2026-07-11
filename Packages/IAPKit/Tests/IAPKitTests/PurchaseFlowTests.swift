//
//  PurchaseFlowTests.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Testing
import IAPKit
import IAPKitTesting

@Suite("购买流程")
@MainActor
struct PurchaseFlowTests {

    @Test("购买成功：确认→授予→finish→权益生效")
    func successfulPurchaseGrantsEntitlementAndFinishes() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await spy.setFinishedCountProvider { await mock.finishedTransactionIDs.count }
        let transaction = TransactionFixtures.nonConsumable(id: 1, productID: "com.test.premium")
        await mock.stubPurchaseResult(.success(.verified(transaction)))
        let store = makeStore(delegate: spy, client: mock)

        let outcome = try await store.purchase(productID: "com.test.premium")

        guard case .success(let purchased) = outcome else {
            Issue.record("Expected .success, got \(outcome)")
            return
        }
        #expect(purchased.id == 1)
        #expect(store.checkEntitled(to: "com.test.premium"))
        #expect(await mock.finishedTransactionIDs == [1])
        // 调用序列：confirm 先于 grant，grant 时尚未 finish
        #expect(await spy.events == [.confirm(1), .granted(1)])
        #expect(await spy.finishedCountAtGrant == 0)
    }

    @Test("用户取消：无授予、无 finish、无委托调用")
    func cancelledPurchaseHasNoSideEffects() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await mock.stubPurchaseResult(.userCancelled)
        let store = makeStore(delegate: spy, client: mock)

        let outcome = try await store.purchase(productID: "com.test.premium")

        guard case .userCancelled = outcome else {
            Issue.record("Expected .userCancelled, got \(outcome)")
            return
        }
        #expect(await mock.purchaseCallCount == 1)
        #expect(await mock.finishedTransactionIDs.isEmpty)
        #expect(await spy.events.isEmpty)
        #expect(store.entitlements.entitlements.isEmpty)
    }

    @Test("Ask to Buy：返回 pending，不授予")
    func pendingPurchaseReturnsPending() async throws {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await mock.stubPurchaseResult(.pending)
        let store = makeStore(delegate: spy, client: mock)

        let outcome = try await store.purchase(productID: "com.test.premium")

        guard case .pending = outcome else {
            Issue.record("Expected .pending, got \(outcome)")
            return
        }
        #expect(await spy.events.isEmpty)
        #expect(store.entitlements.entitlements.isEmpty)
    }

    @Test("购买抛错：包装为 purchaseFailed")
    func purchaseErrorIsWrapped() async {
        let mock = MockStoreKitClient()
        await mock.stubPurchaseError(TestError(code: 7))
        let store = makeStore(client: mock)

        do {
            _ = try await store.purchase(productID: "com.test.premium")
            Issue.record("Expected purchase to throw")
        } catch let error as IAPError {
            guard case .purchaseFailed(let underlying) = error else {
                Issue.record("Expected .purchaseFailed, got \(error)")
                return
            }
            #expect(underlying as? TestError == TestError(code: 7))
        } catch {
            Issue.record("Expected IAPError, got \(error)")
        }
    }

    @Test("验证失败：抛 verificationFailed，不授予，默认不 finish")
    func unverifiedPurchaseThrowsAndDoesNotGrant() async {
        let mock = MockStoreKitClient()
        let spy = SpyDelegate()
        await mock.stubPurchaseResult(.success(.unverified(transactionID: 9, message: "bad signature")))
        let store = makeStore(delegate: spy, client: mock)

        do {
            _ = try await store.purchase(productID: "com.test.premium")
            Issue.record("Expected purchase to throw")
        } catch let error as IAPError {
            guard case .verificationFailed(let transactionID, _) = error else {
                Issue.record("Expected .verificationFailed, got \(error)")
                return
            }
            #expect(transactionID == 9)
        } catch {
            Issue.record("Expected IAPError, got \(error)")
        }
        #expect(await spy.events == [.verificationFailure(9)])
        #expect(await mock.finishedTransactionIDs.isEmpty)
        #expect(store.entitlements.entitlements.isEmpty)
    }

    @Test("appAccountToken：配置默认值透传到购买请求")
    func defaultAppAccountTokenIsForwarded() async throws {
        let mock = MockStoreKitClient()
        let token = UUID()
        await mock.stubPurchaseResult(.userCancelled)
        let store = makeStore(defaultAppAccountToken: token, client: mock)

        _ = try await store.purchase(productID: "com.test.premium")

        #expect(await mock.lastPurchaseOptions?.appAccountToken == token)
    }

    @Test("appAccountToken：单次 options 覆盖配置默认值")
    func perPurchaseTokenOverridesDefault() async throws {
        let mock = MockStoreKitClient()
        let defaultToken = UUID()
        let overrideToken = UUID()
        await mock.stubPurchaseResult(.userCancelled)
        let store = makeStore(defaultAppAccountToken: defaultToken, client: mock)

        _ = try await store.purchase(
            productID: "com.test.premium",
            options: PurchaseOptions(appAccountToken: overrideToken)
        )

        #expect(await mock.lastPurchaseOptions?.appAccountToken == overrideToken)
    }

    @Test("商品加载：按声明顺序排序，缺失 ID 不报错")
    func fetchProductsSortsAndToleratesMissing() async throws {
        let mock = MockStoreKitClient()
        await mock.stubProducts([
            TransactionFixtures.product(id: "com.test.coins100", type: .consumable),
            TransactionFixtures.product(id: "com.test.premium", type: .nonConsumable),
        ])
        let store = makeStore(
            productIdentifiers: ["com.test.premium", "com.test.coins100", "com.test.missing"],
            client: mock
        )

        let products = try await store.fetchProducts()

        #expect(products.map(\.id) == ["com.test.premium", "com.test.coins100"])
        #expect(store.product(for: "com.test.premium") != nil)
        #expect(store.product(for: "com.test.missing") == nil)
    }
}
