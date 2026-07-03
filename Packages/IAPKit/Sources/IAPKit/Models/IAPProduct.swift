//
//  IAPProduct.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import StoreKit

/// 内购商品类型。
public enum IAPProductType: String, Sendable, Codable, Hashable {
    case consumable
    case nonConsumable
    case autoRenewable
    case nonRenewing
}

/// 订阅周期单位。
public enum PeriodUnit: String, Sendable, Codable, Hashable {
    case day
    case week
    case month
    case year
}

/// 订阅优惠的付费模式。
public enum PaymentMode: String, Sendable, Codable, Hashable {
    case payAsYouGo
    case payUpFront
    case freeTrial
    case unknown
}

/// 订阅优惠的轻量摘要（首购优惠 / 促销优惠）。
public struct OfferSummary: Sendable, Hashable {
    public let paymentMode: PaymentMode
    public let price: Decimal
    public let displayPrice: String
    public let periodUnit: PeriodUnit
    public let periodValue: Int
    /// 优惠持续的周期个数（如 payAsYouGo 按月付 3 个月）。
    public let periodCount: Int

    public init(
        paymentMode: PaymentMode,
        price: Decimal,
        displayPrice: String,
        periodUnit: PeriodUnit,
        periodValue: Int,
        periodCount: Int
    ) {
        self.paymentMode = paymentMode
        self.price = price
        self.displayPrice = displayPrice
        self.periodUnit = periodUnit
        self.periodValue = periodValue
        self.periodCount = periodCount
    }
}

/// 自动续期订阅的元信息（仅 `IAPProductType.autoRenewable` 商品非空）。
public struct SubscriptionMetadata: Sendable, Hashable {
    /// 订阅组 ID。
    public let groupID: String
    /// 订阅周期单位。
    public let periodUnit: PeriodUnit
    /// 订阅周期长度（如 1 个月、1 年）。
    public let periodValue: Int
    /// 首购优惠摘要，无优惠时为 nil。
    public let introductoryOffer: OfferSummary?

    public init(
        groupID: String,
        periodUnit: PeriodUnit,
        periodValue: Int,
        introductoryOffer: OfferSummary? = nil
    ) {
        self.groupID = groupID
        self.periodUnit = periodUnit
        self.periodValue = periodValue
        self.introductoryOffer = introductoryOffer
    }
}

/// 内购商品的值类型表示。
///
/// 对 StoreKit `Product` 的稳定字段包装，可公开构造，便于单元测试伪造。
public struct IAPProduct: Sendable, Identifiable {

    /// 商品 ID（productID）。
    public let id: String
    public let type: IAPProductType
    public let displayName: String
    /// 商品描述（避开与 `CustomStringConvertible.description` 冲突的命名）。
    public let productDescription: String
    public let price: Decimal
    /// 本地化价格字符串。
    public let displayPrice: String
    /// 订阅元信息，仅自动续期订阅非空。
    public let subscription: SubscriptionMetadata?
    /// 底层 StoreKit `Product`（真实加载时非空；mock 构造为 nil）。
    /// 仅用于需要原生类型的场景（如 `ProductView(for:)`）。
    public let underlying: Product?

    public init(
        id: String,
        type: IAPProductType,
        displayName: String,
        productDescription: String,
        price: Decimal,
        displayPrice: String,
        subscription: SubscriptionMetadata? = nil,
        underlying: Product? = nil
    ) {
        self.id = id
        self.type = type
        self.displayName = displayName
        self.productDescription = productDescription
        self.price = price
        self.displayPrice = displayPrice
        self.subscription = subscription
        self.underlying = underlying
    }
}

// MARK: - Hashable

extension IAPProduct: Hashable {

    /// 相等性与哈希不含 `underlying`，保证 mock 构造值与真实加载值可比较。
    public static func == (lhs: IAPProduct, rhs: IAPProduct) -> Bool {
        lhs.id == rhs.id
            && lhs.type == rhs.type
            && lhs.displayName == rhs.displayName
            && lhs.productDescription == rhs.productDescription
            && lhs.price == rhs.price
            && lhs.displayPrice == rhs.displayPrice
            && lhs.subscription == rhs.subscription
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
