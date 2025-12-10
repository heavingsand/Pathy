import StoreKit

/// StoreKit 交易模型
public struct BUDStoreTransaction {
    /// 交易ID
    public let id: UInt64
    /// 产品ID
    public let productID: String
    /// 购买日期
    public let purchaseDate: Date
    /// 原始交易ID
    public let originalTransactionID: UInt64?
    /// 交易状态
    public let verificationResult: VerificationResult<Transaction>
    /// 订阅过期日期
    public let expiresDate: Date?
    /// 是否已退款
    public let isRefunded: Bool
    
    /// 初始化方法
    /// - Parameter transaction: StoreKit 交易
    public init(transaction: Transaction) {
        self.id = transaction.id
        self.productID = transaction.productID
        self.purchaseDate = transaction.purchaseDate
        self.originalTransactionID = transaction.originalID
        self.verificationResult = .verified(transaction)
        self.expiresDate = transaction.expirationDate
        self.isRefunded = transaction.revocationDate != nil
    }
    
    /// 是否有效订阅
    public var isValidSubscription: Bool {
        guard let expiresDate = expiresDate else { return false }
        return expiresDate > Date() && !isRefunded
    }
} 
