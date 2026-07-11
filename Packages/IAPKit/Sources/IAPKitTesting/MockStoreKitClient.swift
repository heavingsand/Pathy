//
//  MockStoreKitClient.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import IAPKit

/// `StoreKitClient` 的全可编程 mock，供 IAPKit 单测与宿主 App 测试复用。
///
/// 模拟 StoreKit 语义：verified 的非消耗型购买/事件会自动进入 currentEntitlements
/// （撤销/升级取代的条目由权益构建过滤），无需手工同步打桩。
public actor MockStoreKitClient: StoreKitClient {

    // MARK: - Probes（断言探针）

    public private(set) var finishedTransactionIDs: [UInt64] = []
    public private(set) var purchaseCallCount = 0
    public private(set) var lastPurchaseProductID: String?
    public private(set) var lastPurchaseOptions: PurchaseOptions?
    public private(set) var syncCallCount = 0
    public private(set) var fetchProductsCallCount = 0

    /// transactionUpdates 流的活跃订阅者数。测试可先等待订阅建立再 emit，避免事件丢失。
    public var updateSubscriberCount: Int {
        updateContinuations.count
    }

    // MARK: - Private State

    private var stubbedProducts: [IAPProduct] = []
    private var stubbedProductsError: (any Error)?
    private var stubbedPurchaseResult: RawPurchaseResult?
    private var stubbedPurchaseError: (any Error)?
    private var currentEntitlements: [TransactionUpdate] = []
    private var unfinishedTransactions: [TransactionUpdate] = []
    private var stubbedStatuses: [String: [SubscriptionStatusSnapshot]] = [:]
    private var stubbedStatusError: (any Error)?
    private var stubbedSyncError: (any Error)?

    private var updateContinuations: [UUID: AsyncStream<TransactionUpdate>.Continuation] = [:]

    // MARK: - Init

    public init() { }

    // MARK: - Stubbing（打桩）

    public func stubProducts(_ products: [IAPProduct]) {
        stubbedProducts = products
    }

    public func stubProductsError(_ error: (any Error)?) {
        stubbedProductsError = error
    }

    public func stubPurchaseResult(_ result: RawPurchaseResult) {
        stubbedPurchaseResult = result
        stubbedPurchaseError = nil
    }

    public func stubPurchaseError(_ error: any Error) {
        stubbedPurchaseError = error
    }

    /// 设置 currentEntitlements 的初始状态。
    public func stubEntitlements(_ updates: [TransactionUpdate]) {
        currentEntitlements = updates
    }

    /// 设置启动补扫（Transaction.unfinished）返回的交易。
    /// 与真实 StoreKit 一致：verified 的未完成交易同时出现在 currentEntitlements 中。
    public func stubUnfinishedTransactions(_ updates: [TransactionUpdate]) {
        unfinishedTransactions = updates
        for update in updates {
            upsertEntitlement(update)
        }
    }

    public func stubSubscriptionStatuses(_ statuses: [SubscriptionStatusSnapshot], for groupID: String) {
        stubbedStatuses[groupID] = statuses
    }

    public func stubSubscriptionStatusError(_ error: (any Error)?) {
        stubbedStatusError = error
    }

    public func stubSyncError(_ error: (any Error)?) {
        stubbedSyncError = error
    }

    /// 向 transactionUpdates 流注入交易事件（模拟续期、退款、Ask to Buy 批准、跨设备购买）。
    public func emitTransactionUpdate(_ update: TransactionUpdate) {
        upsertEntitlement(update)
        for continuation in updateContinuations.values {
            continuation.yield(update)
        }
    }

    // MARK: - StoreKitClient

    public func fetchProducts(for identifiers: [String]) async throws -> [IAPProduct] {
        fetchProductsCallCount += 1
        if let stubbedProductsError {
            throw stubbedProductsError
        }
        return stubbedProducts.filter { identifiers.contains($0.id) }
    }

    public func purchase(productID: String, options: PurchaseOptions) async throws -> RawPurchaseResult {
        purchaseCallCount += 1
        lastPurchaseProductID = productID
        lastPurchaseOptions = options
        if let stubbedPurchaseError {
            throw stubbedPurchaseError
        }
        let result = stubbedPurchaseResult ?? .userCancelled
        if case .success(let update) = result {
            upsertEntitlement(update)
        }
        return result
    }

    nonisolated public func transactionUpdates() -> AsyncStream<TransactionUpdate> {
        AsyncStream { continuation in
            let id = UUID()
            Task {
                await self.register(continuation, id: id)
            }
            continuation.onTermination = { _ in
                Task {
                    await self.unregister(id)
                }
            }
        }
    }

    public func fetchCurrentEntitlements() async -> [TransactionUpdate] {
        currentEntitlements
    }

    public func fetchUnfinishedTransactions() async -> [TransactionUpdate] {
        unfinishedTransactions
    }

    public func finishTransaction(id: UInt64) async {
        finishedTransactionIDs.append(id)
    }

    public func fetchSubscriptionStatuses(for groupID: String) async throws -> [SubscriptionStatusSnapshot] {
        if let stubbedStatusError {
            throw stubbedStatusError
        }
        return stubbedStatuses[groupID] ?? []
    }

    public func syncAppStore() async throws {
        syncCallCount += 1
        if let stubbedSyncError {
            throw stubbedSyncError
        }
    }

    // MARK: - Private

    private func register(_ continuation: AsyncStream<TransactionUpdate>.Continuation, id: UUID) {
        updateContinuations[id] = continuation
    }

    private func unregister(_ id: UUID) {
        updateContinuations[id] = nil
    }

    /// 模拟 StoreKit 语义：verified 非消耗型交易进入/更新 currentEntitlements。
    /// 退款以同 id、revocationDate 非空的形式覆盖原条目，与真实 StoreKit 的可见结果一致。
    private func upsertEntitlement(_ update: TransactionUpdate) {
        guard case .verified(let transaction) = update,
              transaction.productType != .consumable else { return }

        let index = currentEntitlements.firstIndex { existing in
            if case .verified(let existingTransaction) = existing {
                return existingTransaction.id == transaction.id
            }
            return false
        }
        if let index {
            currentEntitlements[index] = update
        } else {
            currentEntitlements.append(update)
        }
    }
}
