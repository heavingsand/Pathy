//
//  StoreKitClient.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 库内唯一接触 StoreKit 的抽象边界。
///
/// 协议方法只进出 IAPKit 自有模型（StoreKit 的 `Product`/`Transaction` 无公开构造器，
/// 无法在单元测试中伪造），因此该协议之上的全部逻辑可用 `MockStoreKitClient` 纯单测覆盖。
public protocol StoreKitClient: Sendable {

    /// 从 App Store 网络加载商品（`Product.products(for:)`）。
    func fetchProducts(for identifiers: [String]) async throws -> [IAPProduct]

    /// 发起购买。实现内部按 productID 解析已缓存的 `Product`，
    /// 并将 options 转为 `Product.PurchaseOption`。
    /// - Throws: 商品未加载时抛 `IAPError.productNotFound`；购买失败抛底层错误。
    func purchase(productID: String, options: PurchaseOptions) async throws -> RawPurchaseResult

    /// 包装 `Transaction.updates`；每个元素已完成签名验证分流。
    func transactionUpdates() -> AsyncStream<TransactionUpdate>

    /// 包装 `Transaction.currentEntitlements`（全量当前权益）。
    func fetchCurrentEntitlements() async -> [TransactionUpdate]

    /// 包装 `Transaction.unfinished`（启动时防御性补扫）。
    func fetchUnfinishedTransactions() async -> [TransactionUpdate]

    /// finish 指定交易（实现内部持有底层 `Transaction` 引用）。
    func finishTransaction(id: UInt64) async

    /// 包装 `Product.SubscriptionInfo.status(for:)`。
    func fetchSubscriptionStatuses(for groupID: String) async throws -> [SubscriptionStatusSnapshot]

    /// 包装 `AppStore.sync()`（可能弹出 App Store 登录）。
    func syncAppStore() async throws
}
