import StoreKit
import Combine

/// StoreKit 交易管理器
public class BUDStoreTransactionManager {
    /// 单例实例
    public static let shared = BUDStoreTransactionManager()
    
    /// 交易更新发布者
    private let transactionUpdateSubject = PassthroughSubject<BUDStoreTransaction, Never>()
    public var transactionUpdatePublisher: AnyPublisher<BUDStoreTransaction, Never> {
        transactionUpdateSubject.eraseToAnyPublisher()
    }
    
    private var cancellables = Set<AnyCancellable>()
    private var observationTask: Task<Void, Never>?
    
    private init() {
        setupTransactionUpdateMonitoring()
    }
    
    /// 监听交易更新
    public func startObservingTransactions() {
        BUDLog("🔄 [Transaction] Starting transaction observation")
        // Cancel any existing observation task
        observationTask?.cancel()
        
        // Start new observation task
        observationTask = Task { [weak self] in
            guard let self = self else { return }
            
            BUDLog("🔄 [Transaction] Transaction observation task started")
            for await result in Transaction.updates {
                BUDLog("📥 [Transaction] Received transaction update")
                switch result {
                case .verified(let transaction):
                    BUDLog("✅ [Transaction] Transaction verified - ID: \(transaction.id), ProductID: \(transaction.productID)")
                    let storeTransaction = BUDStoreTransaction(transaction: transaction)
                    await transaction.finish()
                    BUDLog("✅ [Transaction] Transaction finished - ID: \(transaction.id)")
                    
                    // Send transaction update notification on main thread
                    await MainActor.run {
                        BUDLog("📢 [Transaction] Posting transaction update notification - ID: \(transaction.id)")
                        NotificationCenter.default.post(
                            name: BUDStoreNotification.transactionUpdated,
                            object: nil,
                            userInfo: [BUDStoreNotification.UserInfoKey.transaction: storeTransaction]
                        )
                        
                        // Send transaction update to publisher
                        self.transactionUpdateSubject.send(storeTransaction)
                        BUDLog("📢 [Transaction] Transaction update sent to publisher - ID: \(transaction.id)")
                    }
                    
                case .unverified:
                    BUDLog("❌ [Transaction] Transaction verification failed")
                }
            }
        }
    }
    
    /// 设置交易更新监听
    private func setupTransactionUpdateMonitoring() {
        transactionUpdatePublisher
            .sink { [weak self] transaction in
                self?.handleTransactionUpdate(transaction)
            }
            .store(in: &cancellables)
    }
    
    /// 处理交易更新
    /// - Parameter transaction: 交易
    private func handleTransactionUpdate(_ transaction: BUDStoreTransaction) {
        // 在这里可以添加额外的交易处理逻辑
    }
    
    /// 获取所有交易
    /// - Returns: 交易数组
    public func getAllTransactions() async throws -> [BUDStoreTransaction] {
        BUDLog("🔄 [Transaction] Fetching all transactions")
        var transactions: [BUDStoreTransaction] = []
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction):
//                BUDLog("✅ [Transaction] Found verified transaction - ID: \(transaction.id), ProductID: \(transaction.productID)")
                transactions.append(BUDStoreTransaction(transaction: transaction))
            case .unverified:
                BUDLog("❌ [Transaction] Found unverified transaction")
                continue
            }
        }
        BUDLog("📊 [Transaction] Total transactions found: \(transactions.count)")
        return transactions
    }
    
    /// 获取最新的交易
    /// - Parameter productID: 产品ID
    /// - Returns: 交易
    public func getLatestTransaction(for productID: String) async throws -> BUDStoreTransaction? {
        BUDLog("🔄 [Transaction] Fetching latest transaction for product: \(productID)")
//        let transactions = try await getAllTransactions()
//        let latestTransaction = transactions.filter { $0.productID == productID }
//            .sorted { $0.purchaseDate > $1.purchaseDate }
//            .first
//        
//        if let transaction = latestTransaction {
//            BUDLog("✅ [Transaction] Found latest transaction - ID: \(transaction.id), Date: \(transaction.purchaseDate)")
//        } else {
//            BUDLog("ℹ️ [Transaction] No transaction found for product: \(productID)")
//        }
        
        let transaction = await Transaction.latest(for: productID)
        guard let transaction = transaction else {
            BUDLog("ℹ️ [Transaction] No transaction found for product: \(productID)")
            return nil
        }
        
        switch transaction {
        case .unverified:
            BUDLog("ℹ️ [Transaction] transaction is not unverified product: \(productID)")
        case .verified(let signedType):
            BUDLog("✅ [Transaction] Found latest transaction - ID: \(signedType.id), Date: \(signedType.purchaseDate)")
            
            let transactionModel = BUDStoreTransaction(transaction: signedType)
            return transactionModel
        }
        
        return nil
    }
    
    deinit {
        observationTask?.cancel()
    }
} 
