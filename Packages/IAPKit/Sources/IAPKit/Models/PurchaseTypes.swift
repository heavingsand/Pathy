//
//  PurchaseTypes.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 单次购买的可选参数。
public struct PurchaseOptions: Sendable {

    /// 绑定到本次购买的用户标识（覆盖 `IAPConfiguration.defaultAppAccountToken`）。
    public var appAccountToken: UUID?
    /// 购买数量，仅消耗型商品有效。
    public var quantity: Int

    public init(appAccountToken: UUID? = nil, quantity: Int = 1) {
        self.appAccountToken = appAccountToken
        self.quantity = quantity
    }
}

/// 购买结果。取消与待审批是正常业务态，不建模为 Error。
public enum PurchaseOutcome: Sendable {
    /// 购买成功，交易已完成验证、服务端确认、授予并 finish。
    case success(IAPTransaction)
    /// 用户在支付面板取消。
    case userCancelled
    /// Ask to Buy / 待付款：批准后经 Transaction.updates 自动走完整管线，
    /// 宿主通过 `entitlementUpdates()` 感知结果。
    case pending
}

/// 购买的原始结果（StoreKitClient 协议边界，由处理管线消费）。
public enum RawPurchaseResult: Sendable {
    case success(TransactionUpdate)
    case userCancelled
    case pending
}
