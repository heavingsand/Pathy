//
//  ConsumableRecord.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 消耗型商品发放记录（幂等键 = transactionID），Codable 便于宿主导出对账。
public struct ConsumableRecord: Sendable, Codable, Hashable, Identifiable {

    public var id: UInt64 { transactionID }

    public let transactionID: UInt64
    public let productID: String
    public let quantity: Int
    public let purchaseDate: Date

    public init(
        transactionID: UInt64,
        productID: String,
        quantity: Int,
        purchaseDate: Date
    ) {
        self.transactionID = transactionID
        self.productID = productID
        self.quantity = quantity
        self.purchaseDate = purchaseDate
    }

    public init(transaction: IAPTransaction) {
        self.init(
            transactionID: transaction.id,
            productID: transaction.productID,
            quantity: transaction.quantity,
            purchaseDate: transaction.purchaseDate
        )
    }
}
