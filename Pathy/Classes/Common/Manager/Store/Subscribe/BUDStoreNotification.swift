import Foundation

/// StoreKit 相关通知
public enum BUDStoreNotification {
    /// 订阅状态更新
    public static let subscriptionStatusUpdated = Notification.Name("BUDStoreSubscriptionStatusUpdated")
    /// 购买成功
    public static let purchaseSucceeded = Notification.Name("BUDStoreNotification.purchaseSucceeded")
    /// 购买失败
    public static let purchaseFailed = Notification.Name("BUDStoreNotification.purchaseFailed")
    /// 恢复购买成功
    public static let restoreSucceeded = Notification.Name("BUDStoreNotification.restoreSucceeded")
    /// 恢复购买失败
    public static let restoreFailed = Notification.Name("BUDStoreRestoreFailed")
    /// 交易更新
    public static let transactionUpdated = Notification.Name("BUDStoreNotification.transactionUpdated")
    
    /// 通知用户信息键值
    public enum UserInfoKey {
        /// 错误信息
        public static let error = "error"
        /// 产品信息
        public static let product = "product"
        /// 交易信息
        public static let transaction = "transaction"
    }
} 