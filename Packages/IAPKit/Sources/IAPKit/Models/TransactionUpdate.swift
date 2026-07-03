//
//  TransactionUpdate.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 交易事件：签名验证已在 StoreKit 适配层完成，域层只见结果。
public enum TransactionUpdate: Sendable {
    /// 通过 App Store 签名验证的交易。
    case verified(IAPTransaction)
    /// 未通过签名验证的交易 —— 绝不授予权益，仅上报。
    case unverified(transactionID: UInt64?, message: String)
}
