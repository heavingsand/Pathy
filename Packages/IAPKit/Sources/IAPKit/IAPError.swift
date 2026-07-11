//
//  IAPError.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// IAPKit 的错误类型。
///
/// - Note: 不提供 Equatable —— 含 underlying error 的 case 无法有意义地比较；测试用 `if case` 匹配。
public enum IAPError: Error, Sendable {
    /// 商品 ID 未在已加载商品中找到（检查 configuration.productIdentifiers 与 App Store Connect 配置）。
    case productNotFound(productID: String)
    /// 商品加载失败（网络或 StoreKit 错误）。
    case productsFetchFailed(underlying: any Error)
    /// 购买请求失败（包装 StoreKitError / Product.PurchaseError）。
    case purchaseFailed(underlying: any Error)
    /// 交易未通过 App Store 签名验证，未授予权益。
    case verificationFailed(transactionID: UInt64?, message: String)
    /// delegate.confirmWithServer 抛出；交易未 finish，将由 Transaction.updates 重投自动重试。
    case serverConfirmationFailed(underlying: any Error)
    /// delegate.deliverConsumable 抛出；交易未 finish，将由 Transaction.updates 重投自动重试。
    case consumableDeliveryFailed(underlying: any Error)
    /// 恢复购买失败（含用户取消 App Store 登录）。
    case restoreFailed(underlying: any Error)
    /// 订阅组状态查询失败。
    case subscriptionStatusFetchFailed(underlying: any Error)
}

// MARK: - LocalizedError

extension IAPError: LocalizedError {

    public var errorDescription: String? {
        switch self {
        case .productNotFound(let productID):
            return "Product \"\(productID)\" was not found among the loaded products."
        case .productsFetchFailed(let underlying):
            return "Failed to fetch products from the App Store: \(underlying.localizedDescription)"
        case .purchaseFailed(let underlying):
            return "The purchase could not be completed: \(underlying.localizedDescription)"
        case .verificationFailed(let transactionID, let message):
            let id = transactionID.map(String.init) ?? "unknown"
            return "Transaction \(id) failed App Store signature verification: \(message)"
        case .serverConfirmationFailed(let underlying):
            return "Server confirmation failed; the transaction remains unfinished and will be retried: \(underlying.localizedDescription)"
        case .consumableDeliveryFailed(let underlying):
            return "Consumable delivery failed; the transaction remains unfinished and will be retried: \(underlying.localizedDescription)"
        case .restoreFailed(let underlying):
            return "Restoring purchases failed: \(underlying.localizedDescription)"
        case .subscriptionStatusFetchFailed(let underlying):
            return "Failed to fetch subscription statuses: \(underlying.localizedDescription)"
        }
    }
}
