//
//  IAPConfiguration.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// IAPStore 的商品与行为配置。
public struct IAPConfiguration: Sendable {

    /// App 全部商品 ID（与 .storekit / App Store Connect 一致）。
    public var productIdentifiers: [String]

    /// 每次购买默认附带的 appAccountToken（`PurchaseOptions` 可逐次覆盖）。
    public var defaultAppAccountToken: UUID?

    /// 验证失败（unverified）的交易是否 finish 以清队列。
    /// 默认 false：保留待重投，避免误吞合法购买。
    public var finishesUnverifiedTransactions: Bool

    /// init 时是否自动补扫未完成交易、拉取商品并刷新权益。默认 true。
    public var loadsOnInit: Bool

    public init(
        productIdentifiers: [String],
        defaultAppAccountToken: UUID? = nil,
        finishesUnverifiedTransactions: Bool = false,
        loadsOnInit: Bool = true
    ) {
        self.productIdentifiers = productIdentifiers
        self.defaultAppAccountToken = defaultAppAccountToken
        self.finishesUnverifiedTransactions = finishesUnverifiedTransactions
        self.loadsOnInit = loadsOnInit
    }
}
