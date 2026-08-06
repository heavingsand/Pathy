//
//  TransactionProcessor.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 交易处理管线：购买直返与 Transaction.updates 监听两条路径的汇合点。
///
/// 顺序铁律：verify → confirmWithServer → grant/deliver → finish → broadcast。
/// finish 永远最后 —— 授予/记账完成前崩溃则由交易重投兜底。
@MainActor
internal final class TransactionProcessor {

    // MARK: - Properties

    /// 权益快照重算完成后回调（IAPStore 用于更新属性并广播）。
    internal var onEntitlementsRefreshed: ((EntitlementSnapshot) -> Void)?
    /// 一笔交易走完管线后回调（IAPStore 用于触发订阅组状态重查）。
    internal var onTransactionProcessed: ((IAPTransaction) -> Void)?

    private let configuration: IAPConfiguration
    private let client: any StoreKitClient
    private let delegate: (any IAPStoreDelegate)?
    private let recordStore: (any ConsumableRecordStore)?

    /// 去重键：同一交易 id 的"正常投递"与"撤销投递"是两个独立事件
    /// （退款时 StoreKit 会以相同 id、revocationDate 非空重投）。
    private struct ProcessedKey: Hashable {
        let transactionID: UInt64
        let revoked: Bool

        init(_ transaction: IAPTransaction) {
            self.transactionID = transaction.id
            self.revoked = transaction.revocationDate != nil
        }
    }

    /// 已成功处理（已 finish）的交易。仅内存态：进程重启后靠 ConsumableRecordStore
    /// 与权益全量重算保证幂等。
    private var processedKeys: Set<ProcessedKey> = []
    /// 处理中的交易：购买直返与监听重投在 await 挂起点可能交错，双重投递只放行一个。
    private var inFlightKeys: Set<ProcessedKey> = []
    /// 本会话内已验证授予的非消耗型交易。`Transaction.currentEntitlements` 在续期 /
    /// 方案变更边界可能出现短暂空档（lapse），或购买已激活订阅时重放的既有交易尚未
    /// 同步进本地缓存；重算快照时并入兜底。过期自动剔除，撤销 / 被升级取代时移除。
    private var grantedCache: [UInt64: IAPTransaction] = [:]

    // MARK: - Init

    internal init(
        configuration: IAPConfiguration,
        client: any StoreKitClient,
        delegate: (any IAPStoreDelegate)?,
        recordStore: (any ConsumableRecordStore)?
    ) {
        self.configuration = configuration
        self.client = client
        self.delegate = delegate
        self.recordStore = recordStore
    }

    // MARK: - Processing

    /// 监听路径：错误只记日志（验证失败已经由 delegate 上报，服务端确认失败等待重投）。
    internal func process(_ update: TransactionUpdate) async {
        do {
            _ = try await processCore(update)
        } catch {
            IAPLogger.info("Transaction processing deferred: \(error.localizedDescription)")
        }
    }

    /// 购买路径：错误上抛给调用方。
    internal func processThrowing(_ update: TransactionUpdate) async throws -> IAPTransaction {
        try await processCore(update)
    }

    /// 从 currentEntitlements 全量重算权益快照并回调广播；
    /// 并入本会话已授予且未过期的交易，弥补本地缓存的同步空档。
    /// （builder 按交易 ID 去重，currentEntitlements 已包含时并入项自动忽略）
    internal func refreshEntitlements() async {
        var updates = await client.fetchCurrentEntitlements()
        grantedCache = grantedCache.filter { Self.checkEntitled($0.value) }
        updates.append(contentsOf: grantedCache.values.map(TransactionUpdate.verified))
        let snapshot = EntitlementBuilder.buildSnapshot(from: updates)
        onEntitlementsRefreshed?(snapshot)
    }

    /// 交易当前是否仍具备权益资格（无到期时间的非消耗型 / 非续期订阅视为长期有效）。
    private static func checkEntitled(_ transaction: IAPTransaction) -> Bool {
        guard let expirationDate = transaction.expirationDate else { return true }
        return expirationDate > Date()
    }

    // MARK: - Private

    private func processCore(_ update: TransactionUpdate) async throws -> IAPTransaction {
        switch update {
        case .unverified(let transactionID, let message):
            await delegate?.handleVerificationFailure(transactionID: transactionID, message: message)
            if configuration.finishesUnverifiedTransactions, let transactionID {
                await client.finishTransaction(id: transactionID)
            }
            throw IAPError.verificationFailed(transactionID: transactionID, message: message)

        case .verified(let transaction):
            return try await processVerified(transaction)
        }
    }

    private func processVerified(_ transaction: IAPTransaction) async throws -> IAPTransaction {
        let key = ProcessedKey(transaction)
        guard !processedKeys.contains(key), !inFlightKeys.contains(key) else {
            return transaction
        }
        inFlightKeys.insert(key)
        defer { inFlightKeys.remove(key) }

        if transaction.revocationDate != nil {
            grantedCache.removeValue(forKey: transaction.id)
            await delegate?.handleEntitlementRevoked(transaction: transaction)
            await client.finishTransaction(id: transaction.id)
            processedKeys.insert(key)
            await refreshEntitlements()
        } else if transaction.isUpgraded {
            // 已被同组更高档位取代：不授予，直接清队列
            grantedCache.removeValue(forKey: transaction.id)
            await client.finishTransaction(id: transaction.id)
            processedKeys.insert(key)
            await refreshEntitlements()
        } else {
            try await processGrant(transaction, key: key)
        }

        onTransactionProcessed?(transaction)
        return transaction
    }

    private func processGrant(_ transaction: IAPTransaction, key: ProcessedKey) async throws {
        do {
            try await delegate?.confirmWithServer(transaction: transaction)
        } catch {
            throw IAPError.serverConfirmationFailed(underlying: error)
        }

        if transaction.productType == .consumable {
            let alreadyDelivered = await recordStore?.checkRecorded(transactionID: transaction.id) ?? false
            if !alreadyDelivered {
                do {
                    try await delegate?.deliverConsumable(transaction: transaction)
                } catch {
                    throw IAPError.consumableDeliveryFailed(underlying: error)
                }
                if let recordStore {
                    do {
                        try await recordStore.save(ConsumableRecord(transaction: transaction))
                    } catch {
                        // 已发放未记账：本次仍会 finish（不会重投），仅崩溃在 finish 前才有重复发放风险
                        IAPLogger.error("Failed to record consumable delivery for transaction \(transaction.id): \(error)")
                    }
                }
            }
            await client.finishTransaction(id: transaction.id)
            processedKeys.insert(key)
        } else {
            await delegate?.handleEntitlementGranted(transaction: transaction)
            await client.finishTransaction(id: transaction.id)
            processedKeys.insert(key)
            if Self.checkEntitled(transaction) {
                grantedCache[transaction.id] = transaction
            }
            await refreshEntitlements()
        }
    }
}
