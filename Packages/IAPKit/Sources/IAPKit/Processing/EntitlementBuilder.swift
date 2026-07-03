//
//  EntitlementBuilder.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 由交易事件列表构建权益快照的纯函数（无状态 → enum）。
internal enum EntitlementBuilder {

    /// 过滤规则：
    /// - 仅 verified 交易
    /// - 剔除已撤销（revocationDate 非空）
    /// - 剔除已被更高档位取代（isUpgraded）
    /// - 剔除消耗型（不属于权益，防御性过滤）
    ///
    /// 不按 expirationDate 过滤 —— `Transaction.currentEntitlements` 在宽限期/账单重试期
    /// 仍会包含已过期日的订阅，此时应保持权益；信任数据源语义。
    internal static func buildSnapshot(
        from updates: [TransactionUpdate],
        at date: Date = Date()
    ) -> EntitlementSnapshot {
        var entitlements: [Entitlement] = []
        var seenTransactionIDs: Set<UInt64> = []

        for update in updates {
            guard case .verified(let transaction) = update else { continue }
            guard transaction.revocationDate == nil else { continue }
            guard !transaction.isUpgraded else { continue }
            guard transaction.productType != .consumable else { continue }
            guard seenTransactionIDs.insert(transaction.id).inserted else { continue }
            entitlements.append(Entitlement(transaction: transaction))
        }

        return EntitlementSnapshot(entitlements: entitlements, updatedAt: date)
    }
}
