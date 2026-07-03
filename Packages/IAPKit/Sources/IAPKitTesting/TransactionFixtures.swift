//
//  TransactionFixtures.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import IAPKit

/// 测试用交易/商品工厂（无状态 → enum）。
public enum TransactionFixtures {

    public static func nonConsumable(
        id: UInt64 = 1,
        productID: String = "com.test.premium",
        appAccountToken: UUID? = nil
    ) -> IAPTransaction {
        IAPTransaction(
            id: id,
            originalID: id,
            productID: productID,
            productType: .nonConsumable,
            purchaseDate: Date(),
            appAccountToken: appAccountToken
        )
    }

    public static func consumable(
        id: UInt64 = 2,
        productID: String = "com.test.coins100",
        quantity: Int = 1
    ) -> IAPTransaction {
        IAPTransaction(
            id: id,
            originalID: id,
            productID: productID,
            productType: .consumable,
            purchaseDate: Date(),
            quantity: quantity
        )
    }

    public static func autoRenewable(
        id: UInt64 = 3,
        productID: String = "com.test.pro.monthly",
        groupID: String = "pro",
        expirationDate: Date = Date().addingTimeInterval(30 * 24 * 3600),
        isUpgraded: Bool = false
    ) -> IAPTransaction {
        IAPTransaction(
            id: id,
            originalID: id,
            productID: productID,
            productType: .autoRenewable,
            purchaseDate: Date(),
            expirationDate: expirationDate,
            subscriptionGroupID: groupID,
            isUpgraded: isUpgraded
        )
    }

    public static func nonRenewing(
        id: UInt64 = 4,
        productID: String = "com.test.seasonpass"
    ) -> IAPTransaction {
        IAPTransaction(
            id: id,
            originalID: id,
            productID: productID,
            productType: .nonRenewing,
            purchaseDate: Date()
        )
    }

    /// 基于已有交易构造其"撤销投递"版本（同 id、revocationDate 非空）。
    public static func revoked(
        base: IAPTransaction,
        revocationDate: Date = Date(),
        reason: RevocationReason = .other
    ) -> IAPTransaction {
        IAPTransaction(
            id: base.id,
            originalID: base.originalID,
            productID: base.productID,
            productType: base.productType,
            purchaseDate: base.purchaseDate,
            expirationDate: base.expirationDate,
            revocationDate: revocationDate,
            revocationReason: reason,
            appAccountToken: base.appAccountToken,
            quantity: base.quantity,
            subscriptionGroupID: base.subscriptionGroupID,
            isUpgraded: base.isUpgraded,
            ownershipType: base.ownershipType,
            jwsRepresentation: base.jwsRepresentation,
            environment: base.environment
        )
    }

    /// 基于已有交易构造家庭共享版本。
    public static func familyShared(base: IAPTransaction) -> IAPTransaction {
        IAPTransaction(
            id: base.id,
            originalID: base.originalID,
            productID: base.productID,
            productType: base.productType,
            purchaseDate: base.purchaseDate,
            expirationDate: base.expirationDate,
            revocationDate: base.revocationDate,
            revocationReason: base.revocationReason,
            appAccountToken: base.appAccountToken,
            quantity: base.quantity,
            subscriptionGroupID: base.subscriptionGroupID,
            isUpgraded: base.isUpgraded,
            ownershipType: .familyShared,
            jwsRepresentation: base.jwsRepresentation,
            environment: base.environment
        )
    }

    public static func product(
        id: String,
        type: IAPProductType,
        price: Decimal = 0.99,
        subscription: SubscriptionMetadata? = nil
    ) -> IAPProduct {
        IAPProduct(
            id: id,
            type: type,
            displayName: "Test \(id)",
            productDescription: "Test product \(id)",
            price: price,
            displayPrice: "$\(price)",
            subscription: subscription
        )
    }
}
