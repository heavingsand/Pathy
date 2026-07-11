//
//  Entitlement.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 一项当前有效的权益（非消耗型商品或有效订阅）。
public struct Entitlement: Sendable, Hashable, Identifiable {

    public var id: UInt64 { transactionID }

    public let transactionID: UInt64
    public let productID: String
    public let productType: IAPProductType
    /// 最新一次交易的购买时间（订阅当前周期的开始时间）。
    public let purchaseDate: Date?
    /// 订阅到期时间；非消耗型与非续期订阅为 nil（非续期订阅的有效期由宿主自行管理）。
    public let expirationDate: Date?
    public let subscriptionGroupID: String?
    public let ownershipType: OwnershipType

    public init(
        transactionID: UInt64,
        productID: String,
        productType: IAPProductType,
        purchaseDate: Date? = nil,
        expirationDate: Date? = nil,
        subscriptionGroupID: String? = nil,
        ownershipType: OwnershipType = .purchased
    ) {
        self.transactionID = transactionID
        self.productID = productID
        self.productType = productType
        self.purchaseDate = purchaseDate
        self.expirationDate = expirationDate
        self.subscriptionGroupID = subscriptionGroupID
        self.ownershipType = ownershipType
    }

    public init(transaction: IAPTransaction) {
        self.init(
            transactionID: transaction.id,
            productID: transaction.productID,
            productType: transaction.productType,
            purchaseDate: transaction.purchaseDate,
            expirationDate: transaction.expirationDate,
            subscriptionGroupID: transaction.subscriptionGroupID,
            ownershipType: transaction.ownershipType
        )
    }
}

/// 某一时刻的全量权益快照。
public struct EntitlementSnapshot: Sendable, Hashable {

    public let entitlements: [Entitlement]
    public let updatedAt: Date

    /// 当前有效权益覆盖的商品 ID 集合。
    public var activeProductIDs: Set<String> {
        Set(entitlements.map(\.productID))
    }

    public static let empty = EntitlementSnapshot(entitlements: [], updatedAt: .distantPast)

    public init(entitlements: [Entitlement], updatedAt: Date) {
        self.entitlements = entitlements
        self.updatedAt = updatedAt
    }

    /// 检查某商品是否有有效权益。
    public func checkActive(productID: String) -> Bool {
        entitlements.contains { $0.productID == productID }
    }
}
