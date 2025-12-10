import Foundation

/// 订阅信息模型
public struct BUDSubscriptionInfo {
    /// 产品ID
    public let productID: String
    /// 是否订阅中
    public let isSubscribed: Bool
    /// 订阅开始日期
    public let startDate: Date?
    /// 订阅过期日期
    public let expireDate: Date?
    /// 是否会自动续费
    public let willAutoRenew: Bool
    /// 订阅状态
    public let status: SubscriptionStatus
    
    /// 订阅状态枚举
    public enum SubscriptionStatus {
        /// 未订阅
        case notSubscribed
        /// 订阅中
        case subscribed
        /// 已取消但仍在有效期内
        case cancelled
        /// 已过期
        case expired
        /// 已退款
        case refunded
    }
    
    /// 初始化方法
    /// - Parameters:
    ///   - productID: 产品ID
    ///   - isSubscribed: 是否订阅中
    ///   - startDate: 订阅开始日期
    ///   - expireDate: 订阅过期日期
    ///   - willAutoRenew: 是否会自动续费
    ///   - status: 订阅状态
    public init(
        productID: String,
        isSubscribed: Bool,
        startDate: Date?,
        expireDate: Date?,
        willAutoRenew: Bool,
        status: SubscriptionStatus
    ) {
        self.productID = productID
        self.isSubscribed = isSubscribed
        self.startDate = startDate
        self.expireDate = expireDate
        self.willAutoRenew = willAutoRenew
        self.status = status
    }
} 