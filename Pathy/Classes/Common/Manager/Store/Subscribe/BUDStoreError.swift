import Foundation

/// StoreKit 相关错误
public enum BUDStoreError: Error {
    /// 产品未找到
    case productNotFound
    /// 购买失败
    case purchaseFailed(Error)
    /// 验证失败
    case verificationFailed(Error)
    /// 恢复购买失败
    case restoreFailed(Error)
    /// 无效的订阅状态
    case invalidSubscriptionStatus
    /// 未知错误
    case unknown(Error)
    
    public var localizedDescription: String {
        switch self {
        case .productNotFound:
            return "未找到订阅产品"
        case .purchaseFailed(let error):
            return "购买失败: \(error.localizedDescription)"
        case .verificationFailed(let error):
            return "验证失败: \(error.localizedDescription)"
        case .restoreFailed(let error):
            return "恢复购买失败: \(error.localizedDescription)"
        case .invalidSubscriptionStatus:
            return "无效的订阅状态"
        case .unknown(let error):
            return "未知错误: \(error.localizedDescription)"
        }
    }
} 