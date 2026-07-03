//
//  IAPStoreDelegate.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 服务端确认 / 权益授予 / 消耗型发放的委托钩子。
///
/// 全部方法在交易处理管线中被 `await` 调用；实现方自行决定执行上下文（class 或 actor 均可）。
/// 通过 ``IAPStore/init(configuration:delegate:client:consumableRecordStore:)`` 构造注入，
/// store 强持有 —— delegate 不应反向强持有 store。
public protocol IAPStoreDelegate: AnyObject, Sendable {

    /// 交易通过签名验证后、finish 之前调用。
    /// 把 ``IAPTransaction/jwsRepresentation`` 发给服务端校验/入账。
    ///
    /// - Throws: 抛错则本次不 finish；交易将由 `Transaction.updates` 重投（稍后或下次启动），
    ///   实现自动重试 —— 崩溃/断网都不丢单。
    /// - Note: 默认实现为空（无服务端模式，直接进入授予阶段）。
    func confirmWithServer(transaction: IAPTransaction) async throws

    /// 非消耗型/订阅权益已授予（服务端确认已通过，即将 finish）。用于解锁本地功能、埋点。
    /// - Important: 交易可能重投（如上次崩溃在 finish 前），实现应幂等。
    func handleEntitlementGranted(transaction: IAPTransaction) async

    /// 权益被撤销：退款（revocationDate 非空）、家庭共享移除、订阅 revoked。
    /// 宿主应在此回收本地权益并通知服务端。
    func handleEntitlementRevoked(transaction: IAPTransaction) async

    /// 消耗型商品发放。confirmWithServer 通过后调用；正常返回才 finish。
    ///
    /// - Important: 若未注入 ``ConsumableRecordStore``，实现方必须按 `transaction.id`
    ///   幂等去重（交易可能重投）。
    /// - Throws: 抛错则不 finish，交易稍后重投重试。
    func deliverConsumable(transaction: IAPTransaction) async throws

    /// 遇到无法通过 App Store 签名验证的交易（不会授予权益）。用于上报监控。
    func handleVerificationFailure(transactionID: UInt64?, message: String) async
}

// MARK: - Default Implementations

extension IAPStoreDelegate {

    public func confirmWithServer(transaction: IAPTransaction) async throws { }

    public func handleEntitlementGranted(transaction: IAPTransaction) async { }

    public func handleEntitlementRevoked(transaction: IAPTransaction) async { }

    public func deliverConsumable(transaction: IAPTransaction) async throws { }

    public func handleVerificationFailure(transactionID: UInt64?, message: String) async {
        let id = transactionID.map(String.init) ?? "unknown"
        IAPLogger.error("Transaction \(id) failed verification: \(message)")
    }
}
