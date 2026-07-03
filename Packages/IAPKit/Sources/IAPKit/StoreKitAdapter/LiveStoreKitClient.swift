//
//  LiveStoreKitClient.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import StoreKit

/// `StoreKitClient` 的真实 StoreKit 2 实现。
///
/// actor：内部的 Product 缓存与未完成 Transaction 缓存需跨任务安全访问。
public actor LiveStoreKitClient: StoreKitClient {

    // MARK: - Properties

    /// fetchProducts 后填充；purchase 按 ID 解析。
    private var productCache: [String: Product] = [:]
    /// 验证分流后暂存的底层交易；finishTransaction 取用并移除。
    private var unfinishedCache: [UInt64: Transaction] = [:]

    // MARK: - Init

    public init() { }

    // MARK: - StoreKitClient

    public func fetchProducts(for identifiers: [String]) async throws -> [IAPProduct] {
        let storeProducts = try await Product.products(for: identifiers)
        for product in storeProducts {
            productCache[product.id] = product
        }
        return storeProducts.map(StoreKitMapper.mapProduct)
    }

    public func purchase(productID: String, options: PurchaseOptions) async throws -> RawPurchaseResult {
        guard let product = productCache[productID] else {
            throw IAPError.productNotFound(productID: productID)
        }

        var purchaseOptions: Set<Product.PurchaseOption> = []
        if let token = options.appAccountToken {
            purchaseOptions.insert(.appAccountToken(token))
        }
        if options.quantity > 1 {
            purchaseOptions.insert(.quantity(options.quantity))
        }

        let result = try await product.purchase(options: purchaseOptions)
        switch result {
        case .success(let verification):
            cacheUnfinished(verification)
            return .success(StoreKitMapper.mapTransaction(verification))
        case .userCancelled:
            return .userCancelled
        case .pending:
            return .pending
        @unknown default:
            // 未知结果按 pending 处理：若交易最终完成会经 Transaction.updates 送达
            IAPLogger.info("Unknown purchase result for \(productID); treating as pending")
            return .pending
        }
    }

    nonisolated public func transactionUpdates() -> AsyncStream<TransactionUpdate> {
        AsyncStream { continuation in
            let task = Task {
                for await result in Transaction.updates {
                    let update = await self.cacheAndMap(result)
                    continuation.yield(update)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func fetchCurrentEntitlements() async -> [TransactionUpdate] {
        var updates: [TransactionUpdate] = []
        for await result in Transaction.currentEntitlements {
            updates.append(StoreKitMapper.mapTransaction(result))
        }
        return updates
    }

    public func fetchUnfinishedTransactions() async -> [TransactionUpdate] {
        var updates: [TransactionUpdate] = []
        for await result in Transaction.unfinished {
            updates.append(cacheAndMap(result))
        }
        return updates
    }

    public func finishTransaction(id: UInt64) async {
        if let transaction = unfinishedCache.removeValue(forKey: id) {
            await transaction.finish()
            return
        }
        // 缓存 miss（如进程重启后）：遍历未完成队列兜底
        for await result in Transaction.unfinished {
            let transaction = result.unsafePayloadValue
            if transaction.id == id {
                await transaction.finish()
                return
            }
        }
    }

    public func fetchSubscriptionStatuses(for groupID: String) async throws -> [SubscriptionStatusSnapshot] {
        let statuses = try await Product.SubscriptionInfo.status(for: groupID)
        return statuses.map { StoreKitMapper.mapSubscriptionStatus($0, groupID: groupID) }
    }

    public func syncAppStore() async throws {
        try await AppStore.sync()
    }

    // MARK: - Private

    private func cacheAndMap(_ result: VerificationResult<Transaction>) -> TransactionUpdate {
        cacheUnfinished(result)
        return StoreKitMapper.mapTransaction(result)
    }

    /// 暂存底层交易供后续 finish。`unsafePayloadValue` 仅用于取引用，
    /// 是否授予权益一律以验证分流结果为准。
    private func cacheUnfinished(_ result: VerificationResult<Transaction>) {
        let transaction = result.unsafePayloadValue
        unfinishedCache[transaction.id] = transaction
    }
}
