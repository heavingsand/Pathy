//
//  ConsumableRecordStore.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 消耗型发放的幂等账本。
///
/// StoreKit 2 中消耗型交易 finish 后不再出现于 `currentEntitlements`，
/// 账本是"已发放"的唯一凭据：处理管线在调用 `deliverConsumable` 前先
/// ``checkRecorded(transactionID:)``，已记录则跳过发放直接 finish，
/// 从而把交易重投的 at-least-once 语义升级为 exactly-once。
///
/// 宿主可注入自己的实现（如写数据库）；注入 nil 时去重责任归 delegate。
public protocol ConsumableRecordStore: Sendable {

    /// 校验该交易是否已发放（幂等键 = transactionID）。
    func checkRecorded(transactionID: UInt64) async -> Bool

    /// 记录发放。在 `deliverConsumable` 成功后、finish 前写入。
    func save(_ record: ConsumableRecord) async throws

    /// 全部记录（对账/调试用）。
    func allRecords() async -> [ConsumableRecord]

    /// 清空全部记录（登出/测试用）。
    func deleteAllRecords() async
}
