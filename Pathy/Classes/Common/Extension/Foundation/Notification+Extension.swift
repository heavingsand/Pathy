import Foundation

extension Notification.Name {
    /// 网络状态变化通知
    /// 当网络状态发生变化时发送此通知
    public static let networkStatusChanged = Notification.Name("NetworkStatusChanged")
} 