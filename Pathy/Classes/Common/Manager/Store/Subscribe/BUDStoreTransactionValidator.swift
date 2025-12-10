import StoreKit

/// StoreKit 交易验证器
public class BUDStoreTransactionValidator {
    /// 单例实例
    public static let shared = BUDStoreTransactionValidator()
    
    private init() {}
    
    /// 验证交易
    /// - Parameter transaction: 交易
    /// - Returns: 验证结果
    public func validate(_ transaction: BUDStoreTransaction) async throws -> Bool {
        switch transaction.verificationResult {
        case .verified:
            return true
        case .unverified:
            throw BUDStoreError.verificationFailed(NSError())
        }
    }
    
    /// 验证订阅状态
    /// - Parameter productID: 产品ID
    /// - Returns: 是否有效订阅
    public func validateSubscriptionStatus(for productID: String) async throws -> Bool {
        guard let transaction = try await BUDStoreTransactionManager.shared.getLatestTransaction(for: productID) else {
            return false
        }
        
        return transaction.isValidSubscription
    }
    
    /// 验证所有订阅状态
    /// - Returns: 有效订阅的产品ID数组
    public func validateAllSubscriptionStatus() async throws -> [String] {
        let transactions = try await BUDStoreTransactionManager.shared.getAllTransactions()
        return transactions.filter { $0.isValidSubscription }
            .map { $0.productID }
    }
} 