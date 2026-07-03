//
//  SubscriptionStatusSnapshot.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 订阅状态。
public enum SubscriptionState: String, Sendable, Codable, Hashable {
    case subscribed
    case expired
    /// 宽限期：扣款失败但仍应保持权益，提示用户更新付款方式。
    case inGracePeriod
    /// 账单重试期：Apple 正在重试扣款，应保持权益。
    case inBillingRetryPeriod
    /// 已撤销（如家庭共享被移除）。
    case revoked
    case unknown
}

/// 订阅过期原因。
public enum SubscriptionExpirationReason: String, Sendable, Codable, Hashable {
    case autoRenewDisabled
    case billingError
    case didNotConsentToPriceIncrease
    case productUnavailable
    case unknown
}

/// 订阅组内单条订阅的状态快照。
public struct SubscriptionStatusSnapshot: Sendable, Hashable {

    public let groupID: String
    public let state: SubscriptionState
    /// 当前订阅档位的商品 ID。
    public let productID: String?
    public let willAutoRenew: Bool
    /// 升降级去向：下一续期周期将切换到的商品 ID。
    public let autoRenewPreferenceProductID: String?
    public let expirationReason: SubscriptionExpirationReason?
    public let gracePeriodExpirationDate: Date?
    /// 下一次续期时间（当前周期的到期时间）。
    public let renewalDate: Date?

    public init(
        groupID: String,
        state: SubscriptionState,
        productID: String? = nil,
        willAutoRenew: Bool = false,
        autoRenewPreferenceProductID: String? = nil,
        expirationReason: SubscriptionExpirationReason? = nil,
        gracePeriodExpirationDate: Date? = nil,
        renewalDate: Date? = nil
    ) {
        self.groupID = groupID
        self.state = state
        self.productID = productID
        self.willAutoRenew = willAutoRenew
        self.autoRenewPreferenceProductID = autoRenewPreferenceProductID
        self.expirationReason = expirationReason
        self.gracePeriodExpirationDate = gracePeriodExpirationDate
        self.renewalDate = renewalDate
    }
}
