//
//  IAPTransaction.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 交易撤销原因。
public enum RevocationReason: String, Sendable, Codable, Hashable {
    /// 开发者问题导致的退款。
    case developerIssue
    /// 其他原因。
    case other
}

/// 交易归属类型。
public enum OwnershipType: String, Sendable, Codable, Hashable {
    /// 用户本人购买。
    case purchased
    /// 通过家庭共享获得。
    case familyShared
}

/// 已验证交易的值类型表示。
///
/// 对 StoreKit `Transaction` 的稳定字段包装，可公开构造，便于单元测试伪造。
/// 不暴露底层 `Transaction` —— finish 权收在库内，宿主校验服务端使用 ``jwsRepresentation``。
public struct IAPTransaction: Sendable, Hashable, Identifiable, Codable {

    /// 交易 ID，消耗型商品的幂等去重键。
    public let id: UInt64
    /// 原始交易 ID，订阅续期期间保持一致。
    public let originalID: UInt64
    public let productID: String
    public let productType: IAPProductType
    public let purchaseDate: Date
    /// 订阅到期时间（仅订阅有效）。
    public let expirationDate: Date?
    /// 非 nil 表示交易已被退款/撤销，必须回收权益。
    public let revocationDate: Date?
    public let revocationReason: RevocationReason?
    /// 购买时绑定的用户标识，用于服务端关联账号。
    public let appAccountToken: UUID?
    public let quantity: Int
    /// 所属订阅组 ID（仅自动续期订阅有效）。
    public let subscriptionGroupID: String?
    /// true 表示该订阅已被同组更高档位取代，不应授予权益。
    public let isUpgraded: Bool
    public let ownershipType: OwnershipType
    /// App Store 签名的 JWS 串，交给服务端用 App Store Server API 校验。
    public let jwsRepresentation: String
    /// 交易环境（"Production" / "Sandbox" / "Xcode"）。
    public let environment: String

    public init(
        id: UInt64,
        originalID: UInt64,
        productID: String,
        productType: IAPProductType,
        purchaseDate: Date,
        expirationDate: Date? = nil,
        revocationDate: Date? = nil,
        revocationReason: RevocationReason? = nil,
        appAccountToken: UUID? = nil,
        quantity: Int = 1,
        subscriptionGroupID: String? = nil,
        isUpgraded: Bool = false,
        ownershipType: OwnershipType = .purchased,
        jwsRepresentation: String = "",
        environment: String = "Xcode"
    ) {
        self.id = id
        self.originalID = originalID
        self.productID = productID
        self.productType = productType
        self.purchaseDate = purchaseDate
        self.expirationDate = expirationDate
        self.revocationDate = revocationDate
        self.revocationReason = revocationReason
        self.appAccountToken = appAccountToken
        self.quantity = quantity
        self.subscriptionGroupID = subscriptionGroupID
        self.isUpgraded = isUpgraded
        self.ownershipType = ownershipType
        self.jwsRepresentation = jwsRepresentation
        self.environment = environment
    }
}
